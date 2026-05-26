# support-agent-sync

This private repository stores the local Codex WMS/RMS support agents, reusable skill memory, issue creator templates, and optional issue history.

Windows export into this repository:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.ps1"
```

macOS install from this repository after GitHub Desktop pull:

```bash
bash ./install-support-agents-from-local-repo.sh --set-user-environment
```

Restart Codex after installing or pulling changes.
