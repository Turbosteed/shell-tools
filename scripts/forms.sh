#!/bin/bash
#
# Turbosteed Forms Script
#
# Retrieves contact form submissions.
#
# Requirements:
#   - curl, jq (optional but recommended)
#   - TURBOSTEED_ACCOUNT_SID environment variable
#   - TURBOSTEED_API_KEY environment variable
#   - TURBOSTEED_SITE_ID environment variable
#   - TURBOSTEED_API_BASE environment variable (optional, defaults to production)
#
# Usage:
#   ./forms.sh list [--page <formId>]   List form submissions
#   ./forms.sh get <formId>             Get a specific submission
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

show_usage() {
  cat <<EOF
Turbosteed Forms Script

Usage:
  ./forms.sh list [options]           List form submissions
  ./forms.sh get <formId>             Get a specific submission

List Options:
  --all                 Fetch all pages automatically
  --page <formId>       Start after this form ID (for manual pagination)

Environment Variables:
  TURBOSTEED_ACCOUNT_SID  Your account ID
  TURBOSTEED_API_KEY      Your API key
  TURBOSTEED_SITE_ID      Your site ID

Examples:
  ./forms.sh list
  ./forms.sh list --all
  ./forms.sh list --page "form123"
  ./forms.sh get form123
EOF
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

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

  info "Loading form submissions..."

  local auth_header
  auth_header=$(build_auth_header)

  local all_forms="[]"
  local page_count=0
  local next_token="$page_token"
  local more_items=true

  while [[ "$more_items" == "true" ]]; do
    local url="$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/contactForms"
    if [[ -n "$next_token" ]]; then
      url="${url}?lastForm=$(printf '%s' "$next_token" | jq -sRr @uri 2>/dev/null || echo "$next_token")"
    fi

    local response
    response=$(curl -sSf \
      -H "Authorization: $auth_header" \
      "$url" 2>&1) \
      || die "Failed to list forms" 4

    page_count=$((page_count + 1))

    # Merge forms into all_forms
    if command -v jq &> /dev/null; then
      local new_forms
      new_forms=$(echo "$response" | jq -c '.forms // []')
      all_forms=$(echo "$all_forms $new_forms" | jq -s 'add')

      # Get pagination info
      more_items=$(echo "$response" | jq -r '.moreItems // false')
      if [[ "$more_items" == "true" ]]; then
        next_token=$(echo "$response" | jq -r '.forms[-1].formId // empty')
      fi
    else
      echo "$response"
      return
    fi

    # Update progress for --all mode
    if [[ "$fetch_all" == "true" && "$more_items" == "true" ]]; then
      local count
      count=$(echo "$all_forms" | jq 'length')
      echo "→ Loading form submissions... ($count items, page $page_count)" >&2
    fi

    # Break if not fetching all or no more pages
    if [[ "$fetch_all" != "true" ]] || [[ "$more_items" != "true" ]]; then
      break
    fi
  done

  # Output response
  if command -v jq &> /dev/null; then
    local count
    count=$(echo "$all_forms" | jq 'length')

    if [[ "$count" == "0" ]]; then
      echo "No form submissions found."
      return
    fi

    echo ""
    echo "Form Submissions ($count items):"
    echo ""

    echo "$all_forms" | jq -r '
      .[] |
      "  ID: \(.formId)\n  Date: \(.formDate)\n  From: \(.formName // "Anonymous") <\(.formEmail)>" +
      (if .formSubject then "\n  Subject: \(.formSubject)" else "" end) +
      "\n  Message: \(.formMessage | .[0:100])" +
      (if (.formMessage | length) > 100 then "..." else "" end) +
      "\n"
    '

    # Pagination info (only if not using --all and more pages exist)
    if [[ "$fetch_all" != "true" && "$more_items" == "true" ]]; then
      echo "More submissions available. Use --all to fetch all, or --page \"$next_token\" for next page."
    fi
  fi
}

cmd_get() {
  local form_id="$1"

  if [[ -z "$form_id" ]]; then
    die "Form ID is required" 5
  fi

  info "Loading form submission..."

  local auth_header
  auth_header=$(build_auth_header)

  local response
  response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/contactForms/$form_id" 2>&1) \
    || die "Form not found" 3

  # Output response
  if command -v jq &> /dev/null; then
    echo ""
    echo "Form Submission Details:"
    echo ""
    echo "$response" | jq -r '
      "  ID:      \(.formId // "N/A")\n" +
      "  Date:    \(.formDate)\n" +
      "  Name:    \(.formName // "Anonymous")\n" +
      "  Email:   \(.formEmail)\n" +
      (if .formSubject then "  Subject: \(.formSubject)\n" else "" end) +
      "\n  Message:\n\n" +
      (.formMessage | split("\n") | map("    " + .) | join("\n"))
    '
    echo ""
  else
    echo "$response"
  fi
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
    list)
      cmd_list "$@"
      ;;
    get)
      cmd_get "${1:-}"
      ;;
    help|--help|-h)
      show_usage
      ;;
    *)
      die "Unknown command: $command. Use 'list' or 'get'." 5
      ;;
  esac
}

main "$@"
