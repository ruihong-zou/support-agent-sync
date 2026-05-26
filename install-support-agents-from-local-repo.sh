#!/usr/bin/env bash
set -euo pipefail

CODEX_HOME_VALUE="${CODEX_HOME:-$HOME/.codex}"
SUPPORT_LOG_ROOT_VALUE="${SUPPORT_LOG_ROOT:-$HOME/Documents/LOGS}"
SET_USER_ENV=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --codex-home)
      CODEX_HOME_VALUE="${2:-}"
      shift 2
      ;;
    --support-log-root)
      SUPPORT_LOG_ROOT_VALUE="${2:-}"
      shift 2
      ;;
    --set-user-environment)
      SET_USER_ENV=1
      shift
      ;;
    -h|--help)
      echo "Usage: bash install-support-agents-from-local-repo.sh [--codex-home PATH] [--support-log-root PATH] [--set-user-environment]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_SKILLS="$SCRIPT_DIR/codex/skills"
SOURCE_LOGS="$SCRIPT_DIR/LOGS"

if [ ! -d "$SOURCE_SKILLS" ]; then
  echo "Repository skills folder not found: $SOURCE_SKILLS" >&2
  exit 1
fi

mkdir -p "$CODEX_HOME_VALUE/skills"
cp -R "$SOURCE_SKILLS"/. "$CODEX_HOME_VALUE/skills"/

if [ -d "$SOURCE_LOGS" ]; then
  mkdir -p "$SUPPORT_LOG_ROOT_VALUE"
  cp -R "$SOURCE_LOGS"/. "$SUPPORT_LOG_ROOT_VALUE"/
fi

find "$CODEX_HOME_VALUE/skills" -path "*/scripts/*.sh" -type f -exec chmod +x {} \; 2>/dev/null || true
find "$SUPPORT_LOG_ROOT_VALUE" \( -name "*.sh" -o -name "*.command" \) -type f -exec chmod +x {} \; 2>/dev/null || true

if [ "$SET_USER_ENV" -eq 1 ]; then
  ENV_FILE="$HOME/.codex/support-agent-env.sh"
  mkdir -p "$HOME/.codex"
  cat > "$ENV_FILE" <<EOF
export CODEX_HOME="$CODEX_HOME_VALUE"
export SUPPORT_LOG_ROOT="$SUPPORT_LOG_ROOT_VALUE"
EOF

  for profile in "$HOME/.zshrc" "$HOME/.bash_profile"; do
    touch "$profile"
    if ! grep -q 'support-agent-env.sh' "$profile"; then
      {
        echo ''
        echo '# Codex support agent environment'
        echo '[ -f "$HOME/.codex/support-agent-env.sh" ] && . "$HOME/.codex/support-agent-env.sh"'
      } >> "$profile"
    fi
  done

  if command -v launchctl >/dev/null 2>&1; then
    launchctl setenv CODEX_HOME "$CODEX_HOME_VALUE" 2>/dev/null || true
    launchctl setenv SUPPORT_LOG_ROOT "$SUPPORT_LOG_ROOT_VALUE" 2>/dev/null || true
  fi
fi

echo "Installed skills to: $CODEX_HOME_VALUE/skills"
echo "Installed support runtime to: $SUPPORT_LOG_ROOT_VALUE"
echo "Restart Codex before testing."
