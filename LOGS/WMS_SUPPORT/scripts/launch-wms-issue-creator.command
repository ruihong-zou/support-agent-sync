#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "WMS Issue Package Creator"
echo
read -r -p "Project label: " PROJECT
read -r -p "Issue name / ticket: " ISSUE

if [ -z "$PROJECT" ] || [ -z "$ISSUE" ]; then
  echo "Project and issue are required."
  read -r -p "Press Enter to close..."
  exit 2
fi

bash "$SCRIPT_DIR/new-wms-issue.sh" --project "$PROJECT" --issue "$ISSUE"
echo
echo "Created. Put evidence files into the 00_inbox or 01_logs folder."
ACTIVE_PATH_FILE="$(cd "$SCRIPT_DIR/.." && pwd)/CURRENT_ISSUE_PATH.txt"
if [ -f "$ACTIVE_PATH_FILE" ]; then
  ISSUE_PATH="$(cat "$ACTIVE_PATH_FILE")"
  if [ -d "$ISSUE_PATH/00_inbox" ]; then
    open "$ISSUE_PATH/00_inbox" >/dev/null 2>&1 || true
  fi
fi
read -r -p "Press Enter to close..."
