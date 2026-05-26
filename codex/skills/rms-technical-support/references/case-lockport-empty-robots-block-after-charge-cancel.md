# Lockport Case: Empty Robots Blocking Workstation After Charge-Task Cancel

Project:
- `SS_Lockport`

Time window:
- `2026-04-07 07:26` to `07:37`

Robots:
- `1341917`
- `1341474`

Key jobs:
- `191893508` for `1341917`
- `191893547` for `1341474`

Observed symptom:
- empty robots without shelves appeared in the workstation approach or queue corridor
- loaded shelf robots were then blocked near station approach cells

What the logs showed:
- both robots were originally executing `GO_CHARGE_YOURSELF`
- both charging jobs first showed path-planning trouble, including `PATH_NOT_CONNECTED` early and repeated realtime `re-plan failed` with `planReason:THROUGH_DETOURS_CELL`, `failedReason:INF`, and `obstacles:[]`
- after about `600000 ms`, both charging jobs were canceled as unfinished too long
- after cancellation, RMS treated them as obstacle robots and generated `GO_SOMEWHERE_TO_STAY`
- the obstacle move tasks still occupied or passed through workstation approach cells instead of clearing the corridor immediately

Representative evidence:
- `1341917` charge job creation: [athena-2026-04-07-07-04.log:417201](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-04.log:417201)
- `1341917` repeated re-plan failure at `16651005`: [athena-2026-04-07-07-05.log:627801](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:627801)
- `1341917` charge job canceled after timeout: [athena-2026-04-07-07-05.log:643020](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:643020)
- `1341917` obstacle move task added: [athena-2026-04-07-07-05.log:643633](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:643633)
- `1341917` obstacle move snapshot in corridor: [athena-2026-04-07-07-06.log:24643](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:24643)
- `1341474` charge job creation: [athena-2026-04-07-07-04.log:433408](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-04.log:433408)
- `1341474` repeated re-plan failure at `16751005`: [athena-2026-04-07-07-06.log:3138](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:3138)
- `1341474` charge job canceled after timeout: [athena-2026-04-07-07-06.log:8881](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:8881)
- loaded robot detected `1341474` as blocker and RMS tried obstacle handling: [athena-2026-04-07-07-06.log:17249](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:17249)
- `1341474` obstacle move task added: [athena-2026-04-07-07-06.log:17252](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:17252)
- `1341474` obstacle move snapshot stuck at `16751005`: [athena-2026-04-07-07-06.log:24440](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-06.log:24440)

Support interpretation:
- the visible symptom was "empty robots queuing at workstation and blocking production"
- the actual break point was earlier: both robots had charging jobs that could not complete and were canceled after prolonged realtime re-plan failure
- after cancellation, the fallback obstacle-handling task `GO_SOMEWHERE_TO_STAY` did not clear them away from the critical station corridor quickly enough
- so the robot itself was not doing a normal station queue job; it was a downstream blocking symptom caused by `charge-task stall -> cancel -> obstacle move task in corridor`

Operational rule:
- when an empty robot is seen near a workstation with a task on it, do not assume it is doing a normal station queue task
- first check whether its current or previous job is `GO_CHARGE_YOURSELF`
- if yes, check whether it timed out and was converted into `GO_SOMEWHERE_TO_STAY`
- if the rest destination or corridor still overlaps station approach cells, treat it as obstacle-handling blockage rather than ordinary queue logic

For the more precise routing question "why did the charging jobs get pressed down to `16651005` / `16751005`", read:
- `case-lockport-charge-tasks-down-pressed-to-107061.md`


