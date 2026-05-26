#!/usr/bin/env bash
set -euo pipefail

PROJECT=""
ISSUE=""
FORCE=0

if [ -f "$HOME/.codex/support-agent-env.sh" ]; then
  # shellcheck disable=SC1090
  . "$HOME/.codex/support-agent-env.sh"
fi

SUPPORT_ROOT="${RMS_SUPPORT_ROOT:-}"

usage() {
  cat <<'USAGE'
Usage:
  create-rms-issue.sh --project PROJECT --issue ISSUE [--support-root PATH] [--force]

Creates an RMS issue package under the resolved RMS support root and prints ACTIVE_ISSUE_PATH.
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
    --support-root)
      SUPPORT_ROOT="${2:-}"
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

if [ -z "$SUPPORT_ROOT" ]; then
  if [ -n "${SUPPORT_LOG_ROOT:-}" ]; then
    SUPPORT_ROOT="${SUPPORT_LOG_ROOT}/RMS_SUPPORT"
  else
    SUPPORT_ROOT="${HOME}/Documents/LOGS/RMS_SUPPORT"
  fi
fi

normalize_name() {
  printf '%s' "$1" \
    | sed -E 's/[<>:"\/\\|?*]/_/g; s/[[:space:]]+/_/g; s/_+/_/g; s/^_+//; s/_+$//'
}

project_label="$(normalize_name "$PROJECT")"
issue_label="$(normalize_name "$ISSUE")"
issue_root="${SUPPORT_ROOT}/ISSUES/${project_label}_${issue_label}"
template_root="${SUPPORT_ROOT}/TEMPLATES/issue-package"

if [ ! -d "$template_root" ]; then
  echo "Template folder not found: $template_root" >&2
  exit 1
fi

if [ -e "$issue_root" ] && [ "$FORCE" -ne 1 ]; then
  echo "Issue folder already exists: $issue_root" >&2
  echo "Use --force to overwrite template files." >&2
  exit 1
fi

mkdir -p "$issue_root"
cp -R "$template_root"/. "$issue_root"/

cat > "${issue_root}/ISSUE_META.md" <<EOF
# Issue Meta

- Support domain: RMS
- Project label: ${project_label}
- Issue input: ${ISSUE}
- Issue folder: ${project_label}_${issue_label}
- Created at: $(date '+%Y-%m-%d %H:%M:%S')
EOF

mkdir -p "$SUPPORT_ROOT"
printf '%s\n' "$issue_root" > "${SUPPORT_ROOT}/CURRENT_ISSUE_PATH.txt"
cat > "${SUPPORT_ROOT}/CURRENT_ISSUE.json" <<EOF
{
  "domain": "RMS",
  "issue_path": "${issue_root}",
  "issue_folder": "${project_label}_${issue_label}",
  "project_label": "${project_label}",
  "issue_input": "${ISSUE}",
  "updated_at": "$(date '+%Y-%m-%d %H:%M:%S')"
}
EOF

echo "ISSUE_PATH:${issue_root}"
echo "ACTIVE_ISSUE_PATH:${issue_root}"
