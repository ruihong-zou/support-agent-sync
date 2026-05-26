#!/usr/bin/env bash
set -euo pipefail

MODE=""
REPO_URL=""
BRANCH="main"
WORKTREE="${HOME}/Documents/Codex/SupportAgentGit"
CODEX_HOME_VALUE="${CODEX_HOME:-$HOME/.codex}"
SUPPORT_LOG_ROOT_VALUE="${SUPPORT_LOG_ROOT:-$HOME/Documents/LOGS}"
INCLUDE_ISSUES=0
SET_USER_ENV=0
COMMIT_MESSAGE="Sync support agents and issue history"

if [ -f "$HOME/.codex/support-agent-env.sh" ]; then
  # shellcheck disable=SC1091
  . "$HOME/.codex/support-agent-env.sh"
  CODEX_HOME_VALUE="${CODEX_HOME:-$CODEX_HOME_VALUE}"
  SUPPORT_LOG_ROOT_VALUE="${SUPPORT_LOG_ROOT:-$SUPPORT_LOG_ROOT_VALUE}"
fi

usage() {
  cat <<'USAGE'
Usage:
  sync-support-agents-github.sh --mode push --repo-url URL [--include-issues]
  sync-support-agents-github.sh --mode pull --repo-url URL [--set-user-environment]

Options:
  --mode push|pull
  --repo-url URL
  --branch NAME                 Default: main
  --worktree PATH               Default: ~/Documents/Codex/SupportAgentGit
  --codex-home PATH             Default: ~/.codex
  --support-log-root PATH       Default: ~/Documents/LOGS
  --include-issues              Push WMS/RMS historical issue folders too
  --set-user-environment        On pull, update shell profiles and launchctl env
  --commit-message TEXT
USAGE
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      MODE="${2:-}"
      shift 2
      ;;
    --repo-url)
      REPO_URL="${2:-}"
      shift 2
      ;;
    --branch)
      BRANCH="${2:-}"
      shift 2
      ;;
    --worktree)
      WORKTREE="${2:-}"
      shift 2
      ;;
    --codex-home)
      CODEX_HOME_VALUE="${2:-}"
      shift 2
      ;;
    --support-log-root)
      SUPPORT_LOG_ROOT_VALUE="${2:-}"
      shift 2
      ;;
    --include-issues)
      INCLUDE_ISSUES=1
      shift
      ;;
    --set-user-environment)
      SET_USER_ENV=1
      shift
      ;;
    --commit-message)
      COMMIT_MESSAGE="${2:-}"
      shift 2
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

if [ "$MODE" != "push" ] && [ "$MODE" != "pull" ]; then
  echo "--mode must be push or pull." >&2
  usage >&2
  exit 2
fi

if ! command -v git >/dev/null 2>&1; then
  echo "git was not found. Install git and authenticate with GitHub using SSH, GitHub CLI, or a credential helper." >&2
  exit 1
fi

ensure_repo() {
  if [ -d "$WORKTREE/.git" ]; then
    git -C "$WORKTREE" fetch origin
    git -C "$WORKTREE" checkout "$BRANCH"
    git -C "$WORKTREE" pull --ff-only origin "$BRANCH"
    return
  fi

  if [ -z "$REPO_URL" ]; then
    echo "--repo-url is required when the local Git worktree does not already exist." >&2
    exit 2
  fi

  mkdir -p "$(dirname "$WORKTREE")"
  git clone "$REPO_URL" "$WORKTREE"
  if git -C "$WORKTREE" rev-parse --verify "refs/remotes/origin/$BRANCH" >/dev/null 2>&1; then
    git -C "$WORKTREE" checkout "$BRANCH"
    git -C "$WORKTREE" pull --ff-only origin "$BRANCH"
  else
    git -C "$WORKTREE" checkout -B "$BRANCH"
  fi
}

copy_replace() {
  local source="$1"
  local destination="$2"

  if [ ! -e "$source" ]; then
    echo "Skipping missing path: $source" >&2
    return
  fi

  mkdir -p "$(dirname "$destination")"
  rm -rf "$destination"
  cp -R "$source" "$destination"
}

push_state() {
  local skills_root="$CODEX_HOME_VALUE/skills"
  local target_skills="$WORKTREE/codex/skills"
  local target_logs="$WORKTREE/LOGS"

  for skill in wms-agent rms-support-agent rms-technical-support; do
    if [ ! -d "$skills_root/$skill" ]; then
      echo "Required skill not found: $skills_root/$skill" >&2
      exit 1
    fi
    copy_replace "$skills_root/$skill" "$target_skills/$skill"
  done

  copy_replace "$SUPPORT_LOG_ROOT_VALUE/ISSUE_CREATOR_COMMON" "$target_logs/ISSUE_CREATOR_COMMON"
  copy_replace "$SUPPORT_LOG_ROOT_VALUE/gitlab_version_tool" "$target_logs/gitlab_version_tool"

  for domain in WMS_SUPPORT RMS_SUPPORT; do
    copy_replace "$SUPPORT_LOG_ROOT_VALUE/$domain/scripts" "$target_logs/$domain/scripts"
    copy_replace "$SUPPORT_LOG_ROOT_VALUE/$domain/TEMPLATES" "$target_logs/$domain/TEMPLATES"
    if [ "$INCLUDE_ISSUES" -eq 1 ]; then
      copy_replace "$SUPPORT_LOG_ROOT_VALUE/$domain/ISSUES" "$target_logs/$domain/ISSUES"
    fi
  done

  rm -rf "$target_logs/gitlab_version_tool/.venv" "$target_logs/gitlab_version_tool/__pycache__"
  find "$WORKTREE" -type d -name "__pycache__" -prune -exec rm -rf {} + 2>/dev/null || true

  if [ ! -f "$WORKTREE/.gitignore" ]; then
    cat > "$WORKTREE/.gitignore" <<'EOF'
.DS_Store
._*
Thumbs.db
desktop.ini
*.tmp
*.bak
*.zip
*.7z
*.rar
*.lock
__pycache__/
.venv/
node_modules/
EOF
  fi

  git -C "$WORKTREE" add -A
  if [ -z "$(git -C "$WORKTREE" status --porcelain)" ]; then
    echo "NO_CHANGES"
    return
  fi

  git -C "$WORKTREE" commit -m "$COMMIT_MESSAGE"
  git -C "$WORKTREE" push origin "$BRANCH"
  echo "PUSHED:$WORKTREE"
}

pull_state() {
  local source_skills="$WORKTREE/codex/skills"
  local source_logs="$WORKTREE/LOGS"

  if [ ! -d "$source_skills" ]; then
    echo "Repository skills folder not found: $source_skills" >&2
    exit 1
  fi

  mkdir -p "$CODEX_HOME_VALUE/skills"
  cp -R "$source_skills"/. "$CODEX_HOME_VALUE/skills"/

  if [ -d "$source_logs" ]; then
    mkdir -p "$SUPPORT_LOG_ROOT_VALUE"
    cp -R "$source_logs"/. "$SUPPORT_LOG_ROOT_VALUE"/
  fi

  find "$CODEX_HOME_VALUE/skills" -path "*/scripts/*.sh" -type f -exec chmod +x {} \; 2>/dev/null || true
  find "$SUPPORT_LOG_ROOT_VALUE" \( -name "*.sh" -o -name "*.command" \) -type f -exec chmod +x {} \; 2>/dev/null || true

  if [ "$SET_USER_ENV" -eq 1 ]; then
    local env_file="$HOME/.codex/support-agent-env.sh"
    mkdir -p "$HOME/.codex"
    cat > "$env_file" <<EOF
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

  echo "PULLED_SKILLS:$CODEX_HOME_VALUE/skills"
  echo "PULLED_SUPPORT_RUNTIME:$SUPPORT_LOG_ROOT_VALUE"
  if [ "$SET_USER_ENV" -eq 1 ]; then
    echo "Shell environment was updated. On macOS, launchctl was also updated for GUI apps. Restart Codex before testing."
  else
    echo "Restart Codex before testing."
  fi
}

ensure_repo

if [ "$MODE" = "push" ]; then
  push_state
else
  pull_state
fi
