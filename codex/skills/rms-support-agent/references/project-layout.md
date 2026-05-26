# RMS Support Project Layout

Use this reference when the user asks where to place logs, SQL, screenshots, replay data, or source code for an RMS case.

## Recommended Root

Default local root uses the resolved RMS support root:

1. `$env:RMS_SUPPORT_ROOT`
2. `$env:SUPPORT_LOG_ROOT\RMS_SUPPORT`
3. `D:\LOGS\RMS_SUPPORT` when it exists
4. `%USERPROFILE%\Documents\LOGS\RMS_SUPPORT` on Windows, or `$HOME/Documents/LOGS/RMS_SUPPORT` on macOS/Linux

Legacy local root:

```text
D:\LOGS\RMS_SUPPORT\projects
```

Recommended case folder:

```text
D:\LOGS\RMS_SUPPORT\projects\<PROJECT>\<YYYY-MM-DD>\<ISSUE_ID_OR_SHORT_NAME>\
```

Recommended subfolders:

```text
logs\
sql\
screenshots\
replay\
code\
notes\
exports\
```

## Naming Rules

Prefer stable, searchable names:

- project: use the same project key every time, for example `SS_RENO`, `CN_JMSHEIN`, `HK_PNS`, `UK_GOOD`
- date: use the incident date in local site time if known
- issue folder: include ticket id or short symptom, for example `G260410-0203_robot_disconnect`
- logs: keep original filenames whenever possible
- SQL: name by object, for example `job_740396241.sql`, `robot_5441101.sql`, `resource_lock_64601235.sql`

## Timezone Rule

Always preserve both times when the site timezone differs from the log server timezone:

```text
site time:
log/server time:
offset:
```

If the user says logs have time drift, first identify the file that covers the converted time. Do not analyze a nearby file just because the object appears there.

## Minimum Case Packet

A useful first packet has:

- one central object
- one time window
- one logs folder
- one sentence describing the visible symptom

SQL, replay screenshots, map/config, and source code can be added later after logs narrow the suspect layer.

## Source Code

If source code is needed, place the exact project tag under the case `code\` or `04_code_refs\` folder, or provide the local path. The agent should inspect this project-provided code before falling back to skill code-learning notes. If code is only available in GitLab, provide:

- project repo, usually `system_rms/athena`
- tag or branch, for example `athena-release-5.8.8.43`
- module or class name if already known

Use source as supporting evidence after logs/DB/config, not as the first step.
