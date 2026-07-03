#!/bin/bash
#
# Turbosteed CMS Script
#
# Manages CMS content (schemas and entries).
#
# Requirements:
#   - curl, jq (recommended)
#   - TURBOSTEED_ACCOUNT_SID environment variable
#   - TURBOSTEED_API_KEY environment variable
#   - TURBOSTEED_SITE_ID environment variable
#   - TURBOSTEED_API_BASE environment variable (optional, defaults to production)
#
# Usage:
#   ./cms.sh schema list                           List schemas
#   ./cms.sh schema create <file.json>             Create schema
#   ./cms.sh entry list <schemaId>                 List entries
#   ./cms.sh entry create <schemaId> <file.json>  Create entry
#   ./cms.sh entry publish <schemaId> <entryId>   Publish entry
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
Turbosteed CMS Script

Usage:
  ./cms.sh schema list [options]                 List all schemas
  ./cms.sh schema create <file.json>             Create schema from JSON
  ./cms.sh entry list <schemaId> [options]       List entries in a schema
  ./cms.sh entry create <schemaId> <file.json>   Create entry from JSON
  ./cms.sh entry publish <schemaId> <entryId>    Publish a draft entry

List Options:
  --all                 Fetch all pages automatically
  --page <token>        Pagination token (for manual pagination)

Environment Variables:
  TURBOSTEED_ACCOUNT_SID  Your account ID
  TURBOSTEED_API_KEY      Your API key
  TURBOSTEED_SITE_ID      Your site ID

Examples:
  ./cms.sh schema list
  ./cms.sh schema list --all
  ./cms.sh schema create ./blog-schema.json
  ./cms.sh entry list schema123
  ./cms.sh entry list schema123 --all
  ./cms.sh entry create schema123 ./post.json
  ./cms.sh entry publish schema123 entry456

Note:
  Published entries are accessible via:
  https://{your-site}/cms/index/{schemaPublicId}/page-1.json
EOF
}

# ---------------------------------------------------------------------------
# Schema Commands
# ---------------------------------------------------------------------------

cmd_schema_list() {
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

  info "Loading schemas..."

  local auth_header
  auth_header=$(build_auth_header)

  local all_schemas="[]"
  local page_count=0
  local next_token="$page_token"

  while true; do
    local url="$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/cms/schemas"
    if [[ -n "$next_token" ]]; then
      url="${url}?startAt=$(printf '%s' "$next_token" | jq -sRr @uri 2>/dev/null || echo "$next_token")"
    fi

    local response
    response=$(curl -sSf \
      -H "Authorization: $auth_header" \
      "$url" 2>&1) \
      || die "Failed to list schemas" 4

    page_count=$((page_count + 1))

    if command -v jq &> /dev/null; then
      local new_schemas
      new_schemas=$(echo "$response" | jq -c '.data.schemas // []')
      all_schemas=$(echo "$all_schemas $new_schemas" | jq -s 'add')

      next_token=$(echo "$response" | jq -r '.startAt // empty')
    else
      echo "$response"
      return
    fi

    if [[ "$fetch_all" == "true" && -n "$next_token" ]]; then
      local count
      count=$(echo "$all_schemas" | jq 'length')
      echo "→ Loading schemas... ($count items, page $page_count)" >&2
    fi

    if [[ "$fetch_all" != "true" ]] || [[ -z "$next_token" ]]; then
      break
    fi
  done

  if command -v jq &> /dev/null; then
    local count
    count=$(echo "$all_schemas" | jq 'length')

    if [[ "$count" == "0" ]]; then
      echo "No CMS schemas found."
      echo "Create one with: ./cms.sh schema create <file.json>"
      return
    fi

    echo ""
    echo "CMS Schemas ($count):"
    echo ""

    echo "$all_schemas" | jq -r '
      .[] |
      "  \(.display_name // .schema_id)\n" +
      "    ID: \(.schema_id)\n" +
      (if .public_id then "    Public ID: \(.public_id)\n" else "" end) +
      "    Mode: \(.schema_mode // "custom")\n"
    '

    if [[ "$fetch_all" != "true" && -n "$next_token" ]]; then
      echo "More schemas available. Use --all to fetch all, or --page \"$next_token\" for next page."
    fi
  fi
}

cmd_schema_create() {
  local file_path="$1"

  if [[ -z "$file_path" ]]; then
    die "Schema file path is required" 5
  fi

  if [[ ! -f "$file_path" ]]; then
    die "File not found: $file_path" 5
  fi

  # Read and validate JSON
  local schema_data
  schema_data=$(cat "$file_path")

  # Validate JSON syntax
  if command -v jq &> /dev/null; then
    echo "$schema_data" | jq . > /dev/null 2>&1 \
      || die "Invalid JSON in $file_path" 5
  fi

  info "Creating schema..."

  local auth_header
  auth_header=$(build_auth_header)

  local response
  response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -X POST \
    -d "$schema_data" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/cms/schemas" 2>&1) \
    || die "Failed to create schema" 4

  success "Schema created"

  if command -v jq &> /dev/null; then
    local schema_id
    schema_id=$(echo "$response" | jq -r '.data.schema_id // "success"')
    echo "  Schema ID: $schema_id"
  else
    echo "$response"
  fi
}

# ---------------------------------------------------------------------------
# Entry Commands
# ---------------------------------------------------------------------------

cmd_entry_list() {
  local schema_id=""
  local page_token=""
  local fetch_all=false

  # First argument should be schema_id
  if [[ $# -gt 0 && ! "$1" =~ ^-- ]]; then
    schema_id="$1"
    shift
  fi

  # Parse remaining arguments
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

  if [[ -z "$schema_id" ]]; then
    die "Schema ID is required" 5
  fi

  info "Loading entries..."

  local auth_header
  auth_header=$(build_auth_header)

  local all_entries="[]"
  local page_count=0
  local next_token="$page_token"

  while true; do
    local url="$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/cms/schemas/$schema_id/entries"
    if [[ -n "$next_token" ]]; then
      url="${url}?startAt=$(printf '%s' "$next_token" | jq -sRr @uri 2>/dev/null || echo "$next_token")"
    fi

    local response
    response=$(curl -sSf \
      -H "Authorization: $auth_header" \
      "$url" 2>&1) \
      || die "Failed to list entries" 4

    page_count=$((page_count + 1))

    if command -v jq &> /dev/null; then
      local new_entries
      new_entries=$(echo "$response" | jq -c '.data.entries // []')
      all_entries=$(echo "$all_entries $new_entries" | jq -s 'add')

      next_token=$(echo "$response" | jq -r '.startAt // empty')
    else
      echo "$response"
      return
    fi

    if [[ "$fetch_all" == "true" && -n "$next_token" ]]; then
      local count
      count=$(echo "$all_entries" | jq 'length')
      echo "→ Loading entries... ($count items, page $page_count)" >&2
    fi

    if [[ "$fetch_all" != "true" ]] || [[ -z "$next_token" ]]; then
      break
    fi
  done

  if command -v jq &> /dev/null; then
    local count
    count=$(echo "$all_entries" | jq 'length')

    if [[ "$count" == "0" ]]; then
      echo "No entries found in this schema."
      return
    fi

    echo ""
    echo "Entries in schema $schema_id ($count):"
    echo ""

    echo "$all_entries" | jq -r '
      .[] |
      (if .status == "published" then "✓" else "○" end) + " " +
      (.data.title // .slug // .entry_id) + "\n" +
      "    ID: \(.entry_id)\n" +
      "    Status: \(.status)\n" +
      (if .published_at then "    Published: \(.published_at)\n" else "" end)
    '

    # Info about public access
    local has_published
    has_published=$(echo "$all_entries" | jq -r '[.[] | select(.status == "published")] | length')
    if [[ "$has_published" != "0" ]]; then
      echo ""
      echo "Published entries are accessible via:"
      echo "  https://{your-site}/cms/index/{schemaPublicId}/page-1.json"
    fi

    if [[ "$fetch_all" != "true" && -n "$next_token" ]]; then
      echo "More entries available. Use --all to fetch all, or --page \"$next_token\" for next page."
    fi
  fi
}

cmd_entry_create() {
  local schema_id="$1"
  local file_path="$2"

  if [[ -z "$schema_id" ]]; then
    die "Schema ID is required" 5
  fi

  if [[ -z "$file_path" ]]; then
    die "Entry file path is required" 5
  fi

  if [[ ! -f "$file_path" ]]; then
    die "File not found: $file_path" 5
  fi

  # Read and validate JSON
  local entry_data
  entry_data=$(cat "$file_path")

  if command -v jq &> /dev/null; then
    echo "$entry_data" | jq . > /dev/null 2>&1 \
      || die "Invalid JSON in $file_path" 5
  fi

  info "Creating entry..."

  local auth_header
  auth_header=$(build_auth_header)

  local response
  response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -X POST \
    -d "$entry_data" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/cms/schemas/$schema_id/entries" 2>&1) \
    || die "Failed to create entry" 4

  success "Entry created (draft)"

  if command -v jq &> /dev/null; then
    local entry_id
    entry_id=$(echo "$response" | jq -r '.data.entry_id // "success"')
    echo "  Entry ID: $entry_id"
    echo ""
    echo "To publish: ./cms.sh entry publish $schema_id $entry_id"
  else
    echo "$response"
  fi
}

cmd_entry_publish() {
  local schema_id="$1"
  local entry_id="$2"

  if [[ -z "$schema_id" ]]; then
    die "Schema ID is required" 5
  fi

  if [[ -z "$entry_id" ]]; then
    die "Entry ID is required" 5
  fi

  info "Publishing entry..."

  local auth_header
  auth_header=$(build_auth_header)

  local response
  response=$(curl -sSf \
    -H "Authorization: $auth_header" \
    -H "Content-Type: application/json" \
    -X POST \
    -d "{}" \
    "$API_BASE/users/$TURBOSTEED_ACCOUNT_SID/sites/$TURBOSTEED_SITE_ID/cms/schemas/$schema_id/entries/$entry_id/publish" 2>&1) \
    || die "Failed to publish entry" 4

  success "Entry published!"

  if command -v jq &> /dev/null; then
    local public_url
    public_url=$(echo "$response" | jq -r '.data.public_url // empty')
    if [[ -n "$public_url" ]]; then
      echo "  Public URL: $public_url"
    fi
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

  local resource="$1"
  shift

  case "$resource" in
    schema)
      if [[ $# -lt 1 ]]; then
        die "Schema command required: list or create" 5
      fi
      local action="$1"
      shift
      case "$action" in
        list)
          cmd_schema_list "$@"
          ;;
        create)
          cmd_schema_create "${1:-}"
          ;;
        *)
          die "Unknown schema command: $action" 5
          ;;
      esac
      ;;
    entry)
      if [[ $# -lt 1 ]]; then
        die "Entry command required: list, create, or publish" 5
      fi
      local action="$1"
      shift
      case "$action" in
        list)
          cmd_entry_list "$@"
          ;;
        create)
          cmd_entry_create "${1:-}" "${2:-}"
          ;;
        publish)
          cmd_entry_publish "${1:-}" "${2:-}"
          ;;
        *)
          die "Unknown entry command: $action" 5
          ;;
      esac
      ;;
    help|--help|-h)
      show_usage
      ;;
    *)
      die "Unknown resource: $resource. Use 'schema' or 'entry'." 5
      ;;
  esac
}

main "$@"
