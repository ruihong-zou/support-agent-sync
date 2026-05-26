# RMS Support Agent Portability

Use this reference when moving the WMS/RMS support agents to a new device, syncing them through a private GitHub repository, or changing the support workspace away from `D:\LOGS`.

## What To Move

Move these Codex skill folders together:

- `wms-agent`
- `rms-support-agent`
- `rms-technical-support`

Move these support runtime folders if the issue creator GUI should work on the new device:

- `ISSUE_CREATOR_COMMON`
- `gitlab_version_tool`
- `WMS_SUPPORT\scripts`
- `WMS_SUPPORT\TEMPLATES`
- `RMS_SUPPORT\scripts`
- `RMS_SUPPORT\TEMPLATES`

Historical issue folders under `WMS_SUPPORT\ISSUES` and `RMS_SUPPORT\ISSUES` are optional. Do not include them by default if the package only needs the agents and creator templates.

## GitHub Sync

For ongoing multi-device use, prefer a private GitHub repository over zip migration. Do not put a GitHub password in chat or in scripts. Authenticate Git locally with one of these:

- SSH key
- GitHub CLI: `gh auth login`
- Git Credential Manager with a Personal Access Token

Use a private repository because support issue folders can contain customer logs, screenshots, SQL, and project details.

### GitHub Desktop Flow

This is the simplest flow when GitHub Desktop is installed on Windows and macOS.

1. In GitHub Desktop, clone the private repository `ruihong.zou/support-agent-sync` to:

```text
%USERPROFILE%\Documents\GitHub\support-agent-sync
```

2. On Windows, export current agents and lightweight issue history into the cloned repository:

Double-click:

```text
%USERPROFILE%\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.vbs
```

Or run manually:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.ps1"
```

If the repository was cloned somewhere else, pass the path:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.ps1" -RepoPath "C:\path\to\support-agent-sync"
```

3. In GitHub Desktop, review the changes, commit, and push.

The GitHub Desktop export intentionally excludes raw logs, inbox dumps, expanded source trees, and files larger than 50 MB. It is meant to sync reusable analysis history and agent memory, not every original evidence file. Keep full raw evidence on the original machine or move it through a separate large-file channel when needed.

4. On the Mac, clone or pull `ruihong.zou/support-agent-sync` in GitHub Desktop, then run from the local repository folder:

```bash
bash ./install-support-agents-from-local-repo.sh --set-user-environment
```

Restart Codex after installing or pulling changes.

For future syncs:

- Windows -> GitHub: run `export-support-agents-to-local-repo.ps1`, then commit and push in GitHub Desktop.
- GitHub -> Mac: pull in GitHub Desktop, then run `bash ./install-support-agents-from-local-repo.sh --set-user-environment`.
- Mac -> GitHub: use the existing shell sync script or copy updated folders into the local repo, then commit and push in GitHub Desktop.

First push from the main Windows device:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File `
  (Join-Path $codexHome 'skills\rms-support-agent\scripts\sync-support-agents-github.ps1') `
  -Mode Push `
  -RepoUrl "git@github.com:<OWNER>/<PRIVATE_REPO>.git" `
  -IncludeIssues
```

Pull on a Mac:

```bash
git clone git@github.com:<OWNER>/<PRIVATE_REPO>.git "$HOME/Documents/Codex/SupportAgentGit"
bash "$HOME/Documents/Codex/SupportAgentGit/codex/skills/rms-support-agent/scripts/sync-support-agents-github.sh" \
  --mode pull \
  --repo-url "git@github.com:<OWNER>/<PRIVATE_REPO>.git" \
  --set-user-environment
```

After analyzing or updating cases on the Mac, push back:

```bash
bash "$HOME/.codex/skills/rms-support-agent/scripts/sync-support-agents-github.sh" \
  --mode push \
  --repo-url "git@github.com:<OWNER>/<PRIVATE_REPO>.git" \
  --include-issues
```

Then update the Windows device from GitHub:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File `
  (Join-Path $codexHome 'skills\rms-support-agent\scripts\sync-support-agents-github.ps1') `
  -Mode Pull `
  -RepoUrl "git@github.com:<OWNER>/<PRIVATE_REPO>.git" `
  -SetUserEnvironment
```

Use `-IncludeIssues` / `--include-issues` only when the device should upload historical case folders. Without that flag, the sync updates the agents, templates, and creator runtime but does not replace the repository's existing `ISSUES` folders.

GitHub has a hard file-size limit. If issue packages contain very large raw logs, either keep only trimmed evidence windows in the issue folder, remove large archives before pushing, or configure Git LFS for the private repository.

## Path Resolution Rules

Skill root:

- Use `$env:CODEX_HOME\skills` when `CODEX_HOME` is set.
- Otherwise use `$HOME\.codex\skills` on Windows or `$HOME/.codex/skills` on macOS/Linux.

WMS support root:

- Use `$env:WMS_SUPPORT_ROOT` when set.
- Otherwise use `$env:SUPPORT_LOG_ROOT\WMS_SUPPORT` when `SUPPORT_LOG_ROOT` is set.
- Otherwise use `D:\LOGS\WMS_SUPPORT` when that path exists.
- Otherwise fall back to `%USERPROFILE%\Documents\LOGS\WMS_SUPPORT` on Windows or `$HOME/Documents/LOGS/WMS_SUPPORT` on macOS/Linux.

RMS support root:

- Use `$env:RMS_SUPPORT_ROOT` when set.
- Otherwise use `$env:SUPPORT_LOG_ROOT\RMS_SUPPORT` when `SUPPORT_LOG_ROOT` is set.
- Otherwise use `D:\LOGS\RMS_SUPPORT` when that path exists.
- Otherwise fall back to `%USERPROFILE%\Documents\LOGS\RMS_SUPPORT` on Windows or `$HOME/Documents/LOGS/RMS_SUPPORT` on macOS/Linux.

## Export

Use the bundled exporter:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $codexHome 'skills\rms-support-agent\scripts\export-support-agents.ps1')
```

On the main working device, double-click this launcher when a fresh package is needed:

```text
%USERPROFILE%\.codex\skills\rms-support-agent\scripts\package-support-agents.vbs
```

The launcher writes timestamped packages to:

```text
%USERPROFILE%\Documents\Codex\SupportAgentExports
```

Add `-IncludeIssues` only when historical issue folders and logs should be carried to the new device.

## New Device Install

Unzip the exported package and run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SupportLogRoot "D:\LOGS" -SetUserEnvironment
```

If the new device has only one drive, either omit `-SupportLogRoot` and let the installer use `%USERPROFILE%\Documents\LOGS`, or pass an explicit C-drive path:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SetUserEnvironment
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SupportLogRoot "$env:USERPROFILE\Documents\LOGS" -SetUserEnvironment
```

Restart Codex after installation so skill discovery and environment variables are refreshed.

On macOS, unzip the package and run:

```bash
bash ./install-support-agents.sh --set-user-environment
```

This installs skills to:

```text
~/.codex/skills
```

and support runtime files to:

```text
~/Documents/LOGS
```

Restart Codex after installation so it reloads the new skills.

For Codex recognition on macOS, the important path is `~/.codex/skills`. The installer copies skills there by default, so restarting Codex is enough for normal installs. When a custom `--codex-home` or `--support-log-root` is used, `--set-user-environment` writes `~/.codex/support-agent-env.sh`, updates shell profiles, and runs `launchctl setenv` for GUI-launched Codex.

macOS runtime tool launchers after installation:

```bash
open "$HOME/Documents/LOGS/WMS_SUPPORT/scripts/launch-wms-issue-creator.command"
open "$HOME/Documents/LOGS/RMS_SUPPORT/scripts/launch-rms-issue-creator.command"
open "$HOME/Documents/LOGS/gitlab_version_tool/launch_gitlab_version_tool.command"
```

The GitLab version tool requires `python3`; its macOS launcher creates a local `.venv` and installs `requests` if missing. If Python lacks Tk support, install a Python build with `tkinter`.
