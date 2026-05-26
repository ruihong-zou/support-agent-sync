# RMS Code Learning Index

Source baseline learned from local version materials:
- Backend: `D:\LOGS\logs\version\athena-athena-release-5.9.0.30-9ec321eeefead9a9afc43b2181cb5a4aa61e06c0`
- Frontend artifact: `D:\LOGS\logs\version\RMS_frontend_athena-fe-release-5.9.0.21\athena-fe-athena-fe-release-5.9.0.21-f938b5bbdb04f01ee8eda374517b9906295ac391`

Use this folder only after logs, DB, and config have narrowed the suspect layer. Code learning is a navigation aid, not the first evidence source.

Read order for code-backed RMS troubleshooting:
1. Start with `athena-5.9-backend-code-map.md` to identify the layer: API, WTS, RTS, RCS, equipment, or web tools.
2. Read `athena-5.9-log-to-code-entrypoints.md` when a log keyword, class name, or trace phrase needs to be mapped to source.
3. Read `athena-5.9-frontend-code-map.md` only when the issue involves RMS UI, playback, map display, or tool page behavior.
4. Read `athena-wts-rts-job-id-relationship.md` when the user asks how `warehouse_job`, `t_job`, `robot_job_id`, `jobId`, `taskId`, `exeTaskId`, or control `task_sequence_id` relate to each other.
5. Read `athena-instruction-stage-action-taxonomy.md` when the user asks what `GO_DELIVERING`, `GO_RETURN`, `GO_FETCHING`, `GO_SOMEWHERE`, `QUEUE_*`, `TaskInstruction`, `WarehouseStageType`, `JobStageType`, `TaskAction`, `INSTRUCTION`, or `InstructionCode` means.

Version handling:
- Treat `5.9.0.30` backend notes as a baseline. If a project uses another Athena tag, verify the same class or package in that version before making a code-level conclusion.
- If the active issue directory provides project source code, inspect that code before relying on these notes.
- Treat `athena-wts-rts-job-id-relationship.md` as a cross-version pattern learned from `athena-release-5.7.10.25`; verify the listed WTS/RTS classes in the active project tag before making strict code claims.
- Treat `athena-instruction-stage-action-taxonomy.md` as a cross-version movement-instruction taxonomy learned from `athena-release-5.7.10.25`; verify enum counts and exact names in the active project tag if the case depends on a specific version.
- If logs contain a class name not in this baseline, search the active project code first and update this folder after the case ends.
- If the source tree is missing or only contains built artifacts, state that limitation and ask for the relevant source or endpoint/HAR only if the UI behavior itself is the break point.

Long-path note on Windows:
- Some Athena Java files exceed normal Windows path limits. If `Select-String` or `Get-Content` cannot open a listed file, temporarily map the module root with `subst`, read through the short drive, then remove the drive mapping.
- Example pattern: map the long module root to `Z:`, read `Z:\src\main\java\...`, then run `subst Z: /D`.
