#!/bin/bash
#
# Turbosteed Deploy Script
#
# Deploys a static site to Turbosteed by zipping the source directory
# and uploading it to the platform.
#
# Requirements:
#   - curl, jq (optional), zip
#   - TURBOSTEED_ACCOUNT_SID environment variable
#   - TURBOSTEED_API_KEY environment variable
#   - TURBOSTEED_SITE_ID environment variable
#   - TURBOSTEED_API_BASE environment variable (optional, defaults to production)
#
# Usage:
#   ./deploy.sh [source_directory]
#
# Arguments:
#   source_directory  Path to built site (default: ./dist)
#                     Must contain an index.html file
#
# Exit codes:
#   0  Success
#   1  General error
#   2  Authentication failure
#   3  Invalid site or permissions error
#   4  Upload failed
#   6  Invalid configuration
#
# Example:
#   TURBOSTEED_ACCOUNT_SID=abc123 \
#   TURBOSTEED_API_KEY=secret \
#   TURBOSTEED_SITE_ID=site456 \
#   ./deploy.sh ./build
#

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly API_BASE="${TURBOSTEED_API_BASE:-https://api.turbosteed.com/v1}"
readonly MAX_ZIP_SIZE=$((25 * 1024 * 1024))  # 25 MB limit

# Source helper libraries if available
if [[ -f "$SCRIPT_DIR/lib/auth.sh" ]]; then
  source "$SCRIPT_DIR/lib/auth.sh"
fi

# ---------------------------------------------------------------------------
# Validate Environment
# ---------------------------------------------------------------------------

: "${TURBOSTEED_ACCOUNT_SID:?Error: TURBOSTEED_ACCOUNT_SID environment variable is required}"
: "${TURBOSTEED_API_KEY:?Error: TURBOSTEED_API_KEY environment variable is required}"
: "${TURBOSTEED_SITE_ID:?Error: TURBOSTEED_SITE_ID environment variable is required}"

SOURCE_DIR="${1:-./dist}"

# ---------------------------------------------------------------------------
# Helper Functions
# ---------------------------------------------------------------------------

# Display an error message and exit
die() {
  echo "Error: $1" >&2
  exit "${2:-1}"
}

# Display an info message
info() {
  echo "→ $1"
}

# Display a success message
success() {
  echo "✓ $1"
}

# Build the Authorization header for API requests
build_auth_header() {
  local credentials="${TURBOSTEED_ACCOUNT_SID}:${TURBOSTEED_API_KEY}"
  local encoded
  encoded=$(echo -n "$credentials" | base64 | tr -d '\n')
  echo "Basic $encoded"
}

# Extract a JSON field value (works without jq)
json_get() {
  local json="$1"
  local field="$2"

  # Try jq first if available
  if command -v jq &> /dev/null; then
    echo "$json" | jq -r ".$field // empty"
  else
    # Fallback: simple regex extraction
    echo "$json" | grep -o "\"$field\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | \
      sed "s/\"$field\"[[:space:]]*:[[:space:]]*\"//" | sed 's/"$//' || true
  fi
}

# Get file size in bytes (portable)
get_file_size() {
  local file="$1"
  if [[ "$(uname)" == "Darwin" ]]; then
    stat -f%z "$file"
  else
    stat -c%s "$file"
  fi
}

# ---------------------------------------------------------------------------
# Main Script
# ---------------------------------------------------------------------------

main() {
  # Verify source directory exists
  if [[ ! -d "$SOURCE_DIR" ]]; then
    die "Source directory not found: $SOURCE_DIR" 6
  fi

  # Verify index.html exists
  if [[ ! -f "$SOURCE_DIR/index.html" ]]; then
    die "index.html not found in $SOURCE_DIR. Your site must have an index.html file." 6
  fi

  info "Preparing deployment from $SOURCE_DIR"

  # Create zip archive
  local timestamp
  timestamp=$(date +%s)
  ZIP_FILE="/tmp/turbosteed-deploy-${timestamp}.zip"
  local zip_name="deploy-${timestamp}.zip"

  # Ensure cleanup on exit
  trap 'rm -f "$ZIP_FILE"' EXIT

  info "Creating archive..."
  (cd "$SOURCE_DIR" && zip -rq "$ZIP_FILE" . -x "*.map" -x ".DS_Store" -x "node_modules/*")

  # Check zip size
  local zip_size
  zip_size=$(get_file_size "$ZIP_FILE")

  if [[ $zip_size -gt $MAX_ZIP_SIZE ]]; then
    die "Zip file exceeds 25 MB limit ($(($zip_size / 1024 / 1024)) MB). Reduce file sizes or exclude files." 4
  fi

  success "Archive created ($(($zip_size / 1024)) KB)"

  # Build auth header
  local auth_header
  auth_header=$(build_auth_header)

  # Step 1: Get pre-signed upload URL
  info "Requesting upload URL..."

  local upload_response
  upload_response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -d "{\"fileName\": \"$zip_name\"}" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sitesizes/$TURBOSTEED_SITE_ID/getUploadUrl" 2>&1) \
    || die "Failed to get upload URL. Check your credentials." 2

  local upload_url
  upload_url=$(json_get "$upload_response" "uploadTo")

  if [[ -z "$upload_url" ]]; then
    die "Invalid response from server. Could not get upload URL." 4
  fi

  success "Upload URL received"

  # Step 2: Upload zip to pre-signed URL
  info "Uploading site content..."

  curl -sSf -X PUT \
    --data-binary "@$ZIP_FILE" \
    "$upload_url" \
    || die "Upload failed" 4

  success "Upload complete"

  # Step 3: Trigger deployment
  info "Deploying..."

  local deploy_response
  deploy_response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -d "{\"s3Url\": \"$upload_url\"}" \
    -X POST \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/upload" 2>&1) \
    || die "Deployment failed" 4

  success "Deploy complete!"
  echo ""
  echo "Site deployed successfully to Turbosteed."
}

# Run main function
main "$@"
