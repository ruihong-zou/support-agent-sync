# Support Agent Sync Context

This note records the current Windows/Mac synchronization design for the WMS/RMS Codex support agents.

## Goal

Use GitHub Desktop and the private repository `ruihong.zou/support-agent-sync` to synchronize:

- Codex support agent skills
- reusable skill memory
- issue creator scripts and templates
- lightweight completed issue analysis history

Do not synchronize raw historical logs, inbox dumps, or expanded project source trees through GitHub.

## Windows Source Paths

- Codex skills: `%USERPROFILE%\.codex\skills`
- Support runtime root: `D:\LOGS`
- Local GitHub Desktop repo: `%USERPROFILE%\Documents\GitHub\support-agent-sync`
- Double-click exporter shortcut: `%USERPROFILE%\Documents\Codex\SupportAgentExports\同步SupportAgent到GitHubDesktop.lnk`
- Export launcher: `%USERPROFILE%\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.vbs`
- Export script: `%USERPROFILE%\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.ps1`

## Export Policy

The GitHub Desktop export copies:

- `codex/skills/wms-agent`
- `codex/skills/rms-support-agent`
- `codex/skills/rms-technical-support`
- `LOGS/ISSUE_CREATOR_COMMON`
- `LOGS/gitlab_version_tool`
- `LOGS/WMS_SUPPORT/scripts`
- `LOGS/WMS_SUPPORT/TEMPLATES`
- `LOGS/RMS_SUPPORT/scripts`
- `LOGS/RMS_SUPPORT/TEMPLATES`
- lightweight issue history from `WMS_SUPPORT/ISSUES` and `RMS_SUPPORT/ISSUES`

The lightweight issue history keeps root issue notes and useful small analysis files, such as:

- `README.md`
- `ISSUE_META.md`
- `05_case`
- small SQL/config/rule/result files

The export intentionally excludes:

- `00_inbox`
- `01_logs`
- `04_code_refs`
- raw logs
- expanded source code trees
- files larger than 50 MB

This keeps the repo small enough for normal GitHub Desktop push/pull.

## Windows To GitHub

1. Double-click `%USERPROFILE%\Documents\Codex\SupportAgentExports\同步SupportAgent到GitHubDesktop.lnk`.
2. Open GitHub Desktop.
3. Review changed files.
4. Commit to `main`.
5. Push or publish the branch.

On first push, GitHub Desktop may show `Publish branch` instead of `Push origin`. That is expected.

## GitHub To Mac First Install

Clone the repository on Mac with GitHub Desktop to:

```text
~/Documents/GitHub/support-agent-sync
```

Then run:

```bash
cd "$HOME/Documents/GitHub/support-agent-sync"
bash ./install-support-agents-from-local-repo.sh --set-user-environment
```

Restart Codex after installation.

Mac install targets:

- `~/.codex/skills`
- `~/Documents/LOGS`

## Mac To Windows

After Mac changes are committed and pushed:

1. Windows GitHub Desktop: fetch/pull `support-agent-sync`.
2. Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\Documents\GitHub\support-agent-sync\install-support-agents-from-local-repo.ps1" -SetUserEnvironment
```

3. Restart Codex.

## Important Caveat

Codex chat threads are local application state. Cloning this repository on Mac will not automatically show the same Windows chat thread in the Codex UI.

For future optimization, use this file and the repository contents as the portable context. If a specific old chat is needed, export or summarize that chat into `docs/` instead of syncing the entire `.codex/sessions` directory.
