#!/usr/bin/env bash
set -euo pipefail

PROJECT=""
ISSUE=""
FORCE=0

usage() {
  cat <<'USAGE'
Usage:
  new-rms-issue.sh --project PROJECT --issue ISSUE [--force]

Creates an RMS issue package under RMS_SUPPORT/ISSUES and records CURRENT_ISSUE_PATH.txt.
USAGE
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --project)
      PROJECT="${2:-}"
      shift 2
      ;;
    --issue)
      ISSUE="${2:-}"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -z "$PROJECT" ] || [ -z "$ISSUE" ]; then
  echo "Both --project and --issue are required." >&2
  usage >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TEMPLATE_DIR="$ROOT_DIR/TEMPLATES/issue-package"

normalize_name() {
  printf '%s' "$1" | sed -E 's/[<>:"\/\\|?*]/_/g; s/[[:space:]]+/_/g; s/_+/_/g; s/^_+//; s/_+$//'
}

project_label="$(normalize_name "$PROJECT")"
issue_label="$(normalize_name "$ISSUE")"
issue_folder="${project_label}_${issue_label}"
issue_path="$ROOT_DIR/ISSUES/$issue_folder"

if [ ! -d "$TEMPLATE_DIR" ]; then
  echo "Template folder not found: $TEMPLATE_DIR" >&2
  exit 1
fi

if [ -e "$issue_path" ] && [ "$FORCE" -ne 1 ]; then
  echo "Issue folder already exists: $issue_path" >&2
  echo "Use --force to overwrite template files." >&2
  exit 1
fi

mkdir -p "$issue_path"
cp -R "$TEMPLATE_DIR"/. "$issue_path"/

cat > "$issue_path/ISSUE_META.md" <<EOF
# Issue Meta

- Support domain: RMS
- Project label: $project_label
- Issue input: $ISSUE
- Issue folder: $issue_folder
- Created at: $(date '+%Y-%m-%d %H:%M:%S')
EOF

printf '%s\n' "$issue_path" > "$ROOT_DIR/CURRENT_ISSUE_PATH.txt"
cat > "$ROOT_DIR/CURRENT_ISSUE.json" <<EOF
{
  "domain": "RMS",
  "issue_path": "$issue_path",
  "issue_folder": "$issue_folder",
  "project_label": "$project_label",
  "issue_input": "$ISSUE",
  "updated_at": "$(date '+%Y-%m-%d %H:%M:%S')"
}
EOF

echo "ISSUE_PATH:$issue_path"
echo "ACTIVE_ISSUE_PATH:$issue_path"
