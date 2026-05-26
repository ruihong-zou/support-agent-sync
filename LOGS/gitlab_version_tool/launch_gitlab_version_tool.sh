#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_BIN="${PYTHON_BIN:-python3}"
VENV_DIR="$SCRIPT_DIR/.venv"

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "python3 was not found. Install Python 3 first, then run this launcher again." >&2
  exit 1
fi

if [ ! -d "$VENV_DIR" ]; then
  "$PYTHON_BIN" -m venv "$VENV_DIR"
fi

# shellcheck disable=SC1091
. "$VENV_DIR/bin/activate"

set +e
python - <<'PY'
import importlib.util
import sys

if importlib.util.find_spec("requests") is None:
    sys.exit(11)
PY
status=$?
set -e
if [ "$status" -eq 11 ]; then
  python -m pip install --upgrade pip
  python -m pip install requests urllib3
elif [ "$status" -ne 0 ]; then
  exit "$status"
fi

cd "$SCRIPT_DIR"
if python - <<'PY'
import importlib.util
raise SystemExit(0 if importlib.util.find_spec("tkinter") is not None else 1)
PY
then
  exec python "$SCRIPT_DIR/gitlab_version_tool.py"
else
  echo "tkinter is not available. Falling back to CLI mode."
  exec python "$SCRIPT_DIR/gitlab_version_cli.py"
fi
