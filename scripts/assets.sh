#!/bin/bash
#
# Turbosteed Assets Script
#
# Manages site assets (upload, list, delete).
#
# Requirements:
#   - curl, jq (optional)
#   - TURBOSTEED_ACCOUNT_SID environment variable
#   - TURBOSTEED_API_KEY environment variable
#   - TURBOSTEED_SITE_ID environment variable
#   - TURBOSTEED_API_BASE environment variable (optional, defaults to production)
#
# Usage:
#   ./assets.sh upload <file>           Upload a file
#   ./assets.sh list [--page <token>]   List assets
#   ./assets.sh delete <name>           Delete an asset
#
# Exit codes:
#   0  Success
#   1  General error
#   2  Authentication failure
#   3  Resource not found
#   4  Operation failed
#   5  Invalid input
#

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly API_BASE="${TURBOSTEED_API_BASE:-https://api.turbosteed.com/v1}"

# ---------------------------------------------------------------------------
# Validate Environment
# ---------------------------------------------------------------------------

: "${TURBOSTEED_ACCOUNT_SID:?Error: TURBOSTEED_ACCOUNT_SID is required}"
: "${TURBOSTEED_API_KEY:?Error: TURBOSTEED_API_KEY is required}"
: "${TURBOSTEED_SITE_ID:?Error: TURBOSTEED_SITE_ID is required}"

# ---------------------------------------------------------------------------
# Helper Functions
# ---------------------------------------------------------------------------

die() {
  echo "Error: $1" >&2
  exit "${2:-1}"
}

info() {
  echo "→ $1"
}

success() {
  echo "✓ $1"
}

build_auth_header() {
  local credentials="${TURBOSTEED_ACCOUNT_SID}:${TURBOSTEED_API_KEY}"
  local encoded
  encoded=$(echo -n "$credentials" | base64 | tr -d '\n')
  echo "Basic $encoded"
}

# Get MIME type for a file
get_mime_type() {
  local file="$1"
  local ext="${file##*.}"

  case "$ext" in
    jpg|jpeg) echo "image/jpeg" ;;
    png) echo "image/png" ;;
    gif) echo "image/gif" ;;
    webp) echo "image/webp" ;;
    svg) echo "image/svg+xml" ;;
    ico) echo "image/x-icon" ;;
    pdf) echo "application/pdf" ;;
    json) echo "application/json" ;;
    js) echo "application/javascript" ;;
    css) echo "text/css" ;;
    html|htm) echo "text/html" ;;
    txt) echo "text/plain" ;;
    mp4) echo "video/mp4" ;;
    webm) echo "video/webm" ;;
    mp3) echo "audio/mpeg" ;;
    woff) echo "font/woff" ;;
    woff2) echo "font/woff2" ;;
    *) echo "application/octet-stream" ;;
  esac
}

show_usage() {
  cat <<EOF
Turbosteed Assets Script

Usage:
  ./assets.sh upload <file>           Upload a file
  ./assets.sh list [options]          List assets
  ./assets.sh delete <name>           Delete an asset

List Options:
  --all                 Fetch all pages automatically
  --page <token>        Pagination token (for manual pagination)

Environment Variables:
  TURBOSTEED_ACCOUNT_SID  Your account ID
  TURBOSTEED_API_KEY      Your API key
  TURBOSTEED_SITE_ID      Your site ID

Examples:
  ./assets.sh upload ./image.png
  ./assets.sh list
  ./assets.sh list --all
  ./assets.sh list --page "token123"
  ./assets.sh delete image.png
EOF
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

cmd_upload() {
  local file_path="$1"

  if [[ -z "$file_path" ]]; then
    die "File path is required" 5
  fi

  if [[ ! -f "$file_path" ]]; then
    die "File not found: $file_path" 5
  fi

  local file_name
  file_name=$(basename "$file_path")
  local mime_type
  mime_type=$(get_mime_type "$file_name")

  info "Uploading $file_name..."

  local auth_header
  auth_header=$(build_auth_header)

  # Use curl with multipart form data
  local response
  response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -F "file=@$file_path;type=$mime_type" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/assets" 2>&1) \
    || die "Upload failed" 4

  success "Asset uploaded"

  # Try to extract fileUrl from response
  if command -v jq &> /dev/null; then
    local file_url
    file_url=$(echo "$response" | jq -r '.fileUrl // empty')
    if [[ -n "$file_url" ]]; then
      echo "  URL: $file_url"
    fi
  else
    echo "$response"
  fi
}

cmd_list() {
  local page_token=""
  local fetch_all=false

  # Parse arguments
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --all)
        fetch_all=true
        shift
        ;;
      --page)
        page_token="$2"
        shift 2
        ;;
      *)
        die "Unknown option: $1" 5
        ;;
    esac
  done

  info "Loading assets..."

  local auth_header
  auth_header=$(build_auth_header)

  local all_files="[]"
  local page_count=0
  local next_token="$page_token"

  while true; do
    local url="$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/assets"
    if [[ -n "$next_token" ]]; then
      url="${url}?startAt=$(printf '%s' "$next_token" | jq -sRr @uri 2>/dev/null || echo "$next_token")"
    fi

    local response
    response=$(curl -sSf \
      -H "Authorization: $auth_header" \
      "$url" 2>&1) \
      || die "Failed to list assets" 4

    page_count=$((page_count + 1))

    # Merge files into all_files
    if command -v jq &> /dev/null; then
      local new_files
      new_files=$(echo "$response" | jq -c '.files // []')
      all_files=$(echo "$all_files $new_files" | jq -s 'add')

      # Get next page token
      next_token=$(echo "$response" | jq -r '.startAt // empty')
    else
      echo "$response"
      return
    fi

    # Update progress for --all mode
    if [[ "$fetch_all" == "true" && -n "$next_token" ]]; then
      local count
      count=$(echo "$all_files" | jq 'length')
      echo "→ Loading assets... ($count items, page $page_count)" >&2
    fi

    # Break if not fetching all or no more pages
    if [[ "$fetch_all" != "true" ]] || [[ -z "$next_token" ]]; then
      break
    fi
  done

  # Output response
  if command -v jq &> /dev/null; then
    local count
    count=$(echo "$all_files" | jq 'length')

    if [[ "$count" == "0" ]]; then
      echo "No assets found."
      return
    fi

    echo ""
    echo "Assets ($count items):"
    echo ""

    echo "$all_files" | jq -r '.[] | "  \(.filename)  \(.filesizeInBytes // 0) bytes\n    \(.fileUrl)\n"'

    # Pagination info (only if not using --all and more pages exist)
    if [[ "$fetch_all" != "true" && -n "$next_token" ]]; then
      echo "More available. Use --all to fetch all, or --page \"$next_token\" for next page."
    fi
  fi
}

cmd_delete() {
  local asset_name="$1"

  if [[ -z "$asset_name" ]]; then
    die "Asset name is required" 5
  fi

  info "Deleting $asset_name..."

  local auth_header
  auth_header=$(build_auth_header)

  curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -X DELETE \
    -d "{\"assetName\": \"$asset_name\"}" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/assets" \
    || die "Delete failed" 4

  success "Asset deleted: $asset_name"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

main() {
  if [[ $# -lt 1 ]]; then
    show_usage
    exit 1
  fi

  local command="$1"
  shift

  case "$command" in
    upload)
      cmd_upload "${1:-}"
      ;;
    list)
      cmd_list "$@"
      ;;
    delete)
      cmd_delete "${1:-}"
      ;;
    help|--help|-h)
      show_usage
      ;;
    *)
      die "Unknown command: $command. Use 'upload', 'list', or 'delete'." 5
      ;;
  esac
}

main "$@"
