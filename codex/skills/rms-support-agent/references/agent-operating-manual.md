# RMS Support Agent Operating Manual

## Purpose

This agent is the reusable entry point for RMS production troubleshooting in this local workspace. It should feel like a senior RMS support engineer who already knows the user's log folder conventions, Athena log style, code/database references, and accumulated case history.

It wraps the existing `rms-technical-support` skill rather than duplicating it. Use the existing skill for detailed RMS rules, examples, code learning, database learning, and project case references.

## Local Skill Dependencies

Primary:

- sibling skill `../rms-technical-support/SKILL.md` under the same Codex skills root

Relevant reference families inside that skill:

- `references/athena-log-reading-low-token.md`
- `references/athena-rms-log-understanding.md`
- `references/timezone-and-time-drift-notes.md`
- `references/code-learning/code-learning-index.md`
- project case notes under `references/case-*.md`

Local wrapper resources:

- `templates/issue-intake.md`
- `templates/case-summary.md`
- `references/project-layout.md`
- `references/problem-router.md`
- `references/portable-migration.md`
- `scripts/start-rms-issue-creator.ps1`
- `scripts/create-rms-issue.sh`
- `scripts/search-rms-logs.ps1`
- `scripts/find-issue-code.ps1`
- `scripts/export-support-agents.ps1`

## Standard Case Intake

Best input from the user:

```text
Project:
Issue name / ticket:
Date:
Local incident time:
Timezone offset:
Main object:
Symptom:
Logs folder:
SQL / DB evidence:
RMS version / source:
Field replay conclusion:
```

Minimum input to begin:

- one central object, such as `robot_id`, `job_id`, `task_id`, `container_code`, `station_id`, or `cell_code`
- one approximate time window
- logs or a folder where logs are already placed

If the user provides only a screenshot, extract visible time, robot id, task id, sequence id, instruction, path points, and symptom first. Then ask for the corresponding logs only if needed.

## Issue Creator Gate

When the user invokes `rms-support-agent`, decide whether to open the local issue package GUI before analysis.

Launch the creator when:

- the user says this is a new issue, new project, next project, or next problem
- the user provides a new project/date/issue/object that does not match the current active issue
- the user invokes the agent with no active case context in the current conversation
- the user asks where to put logs for a new problem

Do not launch the creator when:

- the user is asking a follow-up on the same project/problem/object/time
- the user asks for a deeper explanation of the same evidence
- the user says the issue is finished and asks to summarize into skills
- the user only asks how the agent or skill is structured

If the classification is ambiguous, prefer launching the creator unless it would interrupt an obvious ongoing analysis thread.

Launch command:

Windows:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $codexHome 'skills\rms-support-agent\scripts\start-rms-issue-creator.ps1') -WaitForCreation
```

macOS/Linux:

```bash
codex_home="${CODEX_HOME:-$HOME/.codex}"
bash "$codex_home/skills/rms-support-agent/scripts/create-rms-issue.sh" --project "<PROJECT>" --issue "<ISSUE>"
```

On macOS/Linux, ask for project and issue name first if either value is missing because the Windows GUI creator is not available.

Without `-WaitForCreation`, the launcher returns immediately and leaves the GUI open for the user. For new issue intake, use `-WaitForCreation` so the conversation can switch to the created issue directory. Do not run the blocking GUI script directly unless the user explicitly asks to debug the GUI.

With `-WaitForCreation`, the launcher waits until the GUI creates the new issue package and then returns `ACTIVE_ISSUE_PATH`. Make that folder the active issue directory for this conversation. Use it as `workdir` for later local commands, file reads, log searches, and case notes. Do not continue using the support root after a new issue has been created unless the user explicitly asks to inspect a different folder.

The current RMS issue state is stored under the resolved RMS support root:

- `CURRENT_ISSUE_PATH.txt`
- `CURRENT_ISSUE.json`

Resolved RMS support root priority:

1. `$env:RMS_SUPPORT_ROOT`
2. `$env:SUPPORT_LOG_ROOT\RMS_SUPPORT`
3. `D:\LOGS\RMS_SUPPORT` when it exists
4. `%USERPROFILE%\Documents\LOGS\RMS_SUPPORT` on Windows, or `$HOME/Documents/LOGS/RMS_SUPPORT` on macOS/Linux

## Evidence Request Priority

Do not ask for everything at once. Request evidence in this order:

1. Correct log window covering the incident time.
2. Adjacent logs if the case crosses file boundaries.
3. SQL rows for affected `warehouse_job`, `robot_job`, `robot_task`, `robot_exe_task`, callbacks, and resource locks.
4. Map/resource/config details such as endpoint, lane, queue, elevator, cell, lock, station, or strategy switch.
5. RMS source code version or relevant module only after logs/DB/config narrow the hypothesis.

If logs have the wrong timezone or wrong date, say so early and request the corrected hour range.

## Code Evidence Priority

Only inspect source code after logs, DB, config, map, or runtime evidence narrows the suspect layer.

When code is needed, check the active issue directory before using the primary RMS skill's baseline code notes:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $codexHome 'skills\rms-support-agent\scripts\find-issue-code.ps1') -Path "<ACTIVE_ISSUE_PATH>"
```

Use this priority:

1. If `CODE_PATH` is returned, inspect that project code directly and treat it as the primary source of truth.
2. If `CODE_ARCHIVE` is returned, ask for or perform extraction before making strict code-level claims.
3. If `NO_CODE_PATH` is returned, use sibling `../rms-technical-support/references/code-learning/*` as the fallback baseline and state that the code path is inferred from known Athena/RMS structure.

Project-provided code wins over skill code-learning notes when they conflict. Skill notes are still useful for choosing likely modules, class names, enums, and search anchors.

## Log Search Discipline

Use platform-native search for RMS logs. On Windows, use PowerShell-native search and do not invoke `rg` or `ripgrep`; on macOS/Linux, use `find`, `grep`, `sed`, and `awk`. User-facing updates should simply say the log search is running.

For large Athena logs:

- search by primary object first
- collect first and last hit line numbers
- inspect small windows around break points
- then search related objects discovered from logs
- summarize repeated snapshots as counts and representative first/middle/last examples

When a local log folder is available, prefer the bundled script for the first pass:

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $codexHome 'skills\rms-support-agent\scripts\search-rms-logs.ps1') -Path "<ACTIVE_ISSUE_PATH>\01_logs" -Pattern "robotId:1355416","jobId=740396241" -StartTime "2026-04-09 05:35:00" -EndTime "2026-04-09 06:15:00" -Context 2 -MaxHits 120
```

Use the script output to choose exact line windows. Do not treat script hits as the final RCA by themselves.

Useful anchors:

- `jobId`
- `warehouseJobIds`
- `robotId`
- `taskId`
- `exeTaskId`
- `commCount`
- `allocatedStatus`
- `waitRobotIds`
- `planReason`
- `pathCost=2147483647`
- `stopReason`
- `callback`
- `finished the job`

## Default Analysis Flow

Use this working sequence:

1. Identify object and time.
2. Locate correct logs.
3. Build expected chain.
4. Find last normal event.
5. Find earliest abnormal event.
6. Identify missing next event.
7. Verify whether it is active rejection or passive waiting.
8. Trace dependency or waiting resource upward.
9. Ask for DB/config/code only when needed.
10. Provide recovery, root cause, long-term fix, and verification.

## Problem Routing

For common symptoms, read `references/problem-router.md` before searching broadly. It maps symptoms such as task not generated, robot not moving, path planning failure, queue blockage, elevator allocation failure, callback mismatch, RS single-lane contention, and disconnect/control mismatch to high-value evidence anchors.

Use the router only to choose the first search anchors. The final conclusion must still come from the case timeline and evidence.

## When User Says "case finished; summarize this issue"

Persist a reusable case note into:

`../rms-technical-support/references`

Then update:

`../rms-technical-support/SKILL.md`

Add only a concise read trigger to the main skill. Put the detailed timeline and case evidence in the reference file.

Recommended case file name:

`case-<project>-<short-root-cause>.md`

The case note should include:

- scope / when to use
- central objects
- expected chain
- actual chain
- key timeline
- exact break point
- final confirmed root cause
- evidence patterns
- recovery
- long-term fix
- verification

## Response Style

Be concise, operational, and evidence-based.

Preferred phrasing:

- `The visible symptom is ..., but the actual break point is ...`
- `This is a downstream waiting symptom caused by ...`
- `The robot itself is not the root cause; it is waiting on ...`
- `Execution appears physically complete but logical closure did not converge.`
- `This issue is likely caused by historical residue or unreleased resource state.`

Avoid:

- vague guesses
- asking for SQL/source before checking logs
- treating row existence as business completion
- calling something a code defect before evidence reaches code level

## Current Mature Patterns

The RMS knowledge base already contains mature patterns for:

- position offset / queue deadlock
- notificationRobotBlocked with invisible occupancy
- timezone mismatch and wrong log window
- lockport charge task detour / downstream queue blockage
- Unilever repeated command and PATH_NOT_CONNECTED after robot rotation
- QR code vs cell code mismatch
- RS swap common lattice shortage
- SS Reno disconnect vs dispatch misunderstanding
- control sequence vs RMS exeTask mismatch
- WTS warehouse job vs RTS robot job relationship
- movement instruction taxonomy
- CN JMSHEIN RS single-lane contention where one RS robot continuously working around a box lane blocks another dependency job

## Mature Workflow Habits From Prior Cases

- If an exact timestamp is provided, find the exact file covering that timestamp before reading adjacent files.
- If a project has timezone drift, convert the site time and log/server time before deciding the primary evidence file.
- If one file lacks the root cause, search adjacent files using the same object ids and discovered dependency ids.
- If repeated path failures exist after a robot pose change, compare the path generated before and after the pose/rotation change.
- If a main job is repeatedly unallocated, trace dependency jobs and resource ownership before calling it a robot issue.
- If hardware says "RMS did not dispatch", verify channel bind/disconnect and control/exeTask sequence before accepting that framing.
