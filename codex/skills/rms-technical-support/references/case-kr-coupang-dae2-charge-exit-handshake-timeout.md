# KR Coupang DAE2 3F: GO_SOMEWHERE handshake timeout after charging exit

## Scope

Use this note when:

- a robot finishes or appears to finish a `GO_CHARGE_YOURSELF` job, then the next `GO_SOMEWHERE_TO_STAY` / `GO_SOMEWHERE` task reports `12001` or `12102`
- RMS repeatedly logs `timeout to send instruction, try to re-send`
- robot snapshots still show old charging state such as `robotPathMode=GO_CHARGING`, `rcvdInstr=GO_CHARGING`, and an old `receivedCommCount`
- charger/resource status looks normal or already released, but the robot does not acknowledge the new task instruction

## Central Example

- Project: `KR Coupang DAE2 3F`
- Incident: different robots repeatedly had sub-task send timeout around workstation / charger area 8
- Main analyzed robot: `3421677`
- Local incident time: `2026-04-24 11:01` to `11:41`
- Previous charging job: `42406821`, instruction `GO_CHARGE_YOURSELF`, charger `8`, cell `15351065`
- New job: `42407048`
- Task / exeTask: `58266853` / `139895255`
- New instruction: `GO_SOMEWHERE`
- Destination: `14851115`
- User-provided code meaning:
  - `12001`: send instruction timeout
  - `12102`: instruction did not finish for a long time

## Evidence Boundary

RMS logs prove the execution break point, but they do not prove the internal robot or charger root cause.

Field/hardware follow-up for this case found that robot-side / charger-side logs were already beyond the seven-day retention period and could not be recovered. Therefore, record the hardware-side cause as a high-probability inference, not as a fully confirmed hardware RCA.

Supported conclusion:

- RMS task generation, allocation, first path planning, task packet build, and send attempt succeeded.
- The robot remained online and `NORMAL` from RMS snapshots.
- Charger 8 appeared compatible and later released / vacant.
- The break occurred at the robot task-instruction handshake: RMS kept sending or retrying `GO_SOMEWHERE`, while the robot kept reporting the previous `GO_CHARGING` instruction and an old `receivedCommCount`.

Not supported by available evidence:

- exact robot controller internal reason
- exact PLC / charger-side release-signal reason
- whether a robot-side timeout, charge-exit state machine delay, docking/undocking signal, or controller mode-refresh defect was the true hardware trigger

## Expected Chain

`GO_CHARGE_YOURSELF completes -> charger resource is released -> RTS creates GO_SOMEWHERE_TO_STAY -> RCS creates exeTask -> path planning succeeds -> RMS sends GO_SOMEWHERE task instruction -> robot ACKs new commCount -> path dispatch starts -> robot moves -> task callback completes`

## Actual Chain

1. The robot had just completed a charging flow.
2. RMS created and planned a new `GO_SOMEWHERE_TO_STAY` job for robot `3421677`.
3. RMS built and sent a `GO_SOMEWHERE` task instruction.
4. The robot did not ACK the new instruction. RMS snapshots continued to show `rcvdInstr=GO_CHARGING` and `receivedCommCount=1094724`.
5. RMS repeatedly retried handshake and raised `12001`, sometimes together with `12102`.
6. The robot eventually changed to `GO_REST` / `rcvdInstr=GO_SOMEWHERE`, then `receivedCommCount` caught up with RMS `commCount`.
7. After ACK convergence, RMS initialized path dispatch and the task completed normally.

## Key Timeline

- `2026-04-24 11:01:56`: RMS assigned `jobId=42407048` to robot `3421677`.
- `2026-04-24 11:01:57`: RCS added exeTask `139895255` and planned path to `14851115`.
- `2026-04-24 11:02:00`: first visible `timeout to send instruction, try to re-send`; robot still reported `GO_CHARGING`, old `receivedCommCount=1094724`, and RMS had advanced `commCount`.
- `2026-04-24 11:28:32`: charger 8 was already `VACANT` / `NORMAL` in RMS equipment snapshot, so the resource was not still occupied from the RMS view.
- `2026-04-24 11:40:17`: RMS was still retrying and rolled the task instruction back for re-send / re-plan.
- `2026-04-24 11:40:26`: first observed transition from `GO_CHARGING` to `GO_REST` / `rcvdInstr=GO_SOMEWHERE`, but `receivedCommCount` had not fully caught up.
- `2026-04-24 11:40:56`: `receivedCommCount=1094789` caught up with `commCount=1094789`; RMS initialized path dispatch.
- `2026-04-24 11:40:58`: task callback became `MOVING`.
- `2026-04-24 11:41:30`: task callback became `COMPLETED` / `ARRIVED`.

## Break Point

The chain stopped at:

`RCS task instruction send -> robot task-instruction ACK`

This is before path dispatch. It is not a path-planning failure and not a destination resource mismatch in the available evidence.

## Probable Root Cause

The visible symptom is `robot sub-task send timeout`, but the more precise RMS-side break point is that the robot did not acknowledge the new `GO_SOMEWHERE` task instruction after a charging job.

High-probability inferred cause:

`robot/charger-side charge-exit state did not converge in time; the robot kept exposing the previous GO_CHARGING instruction state and old receivedCommCount, so RMS handshake retry continued until the robot/controller eventually switched state and ACKed the new commCount.`

Because robot-side / charger-side logs were unavailable due to seven-day retention, keep the wording as "probable" or "inferred" unless new hardware evidence exists.

## Evidence Pattern

Useful log keywords:

- `AbstractTaskInstructionHandshakeHandleStrategy`
- `timeout to send instruction, try to re-send`
- `handshake0`
- `buildTaskPacket`
- `SendTaskInstructionToRobotInReadyInHandler`
- `rollbackTaskInstruction`
- `receivedCommCount`
- `commCount`
- `rcvdInstr=GO_CHARGING`
- `robotPathMode=GO_CHARGING`
- `rcvdInstr=GO_SOMEWHERE`
- `DefaultPathDispatchInitializer`
- `handleReceivePath`

Confirm these fields in snapshots:

- `robotState=NORMAL`
- `robotPositionState=NORMAL`
- `protocol=(BINARY,PROTOCOL_1_0)`
- `ip=<robot ip>`
- `currentExeTask.exeState=SENDED` during send timeout
- `receivedCommCount` stuck behind RMS `commCount`
- `rcvdInstr` still equal to old instruction
- no active `forceCallback=true` or manual recovery evidence

Charger/resource checks:

- charger `connStatus`
- charger `mngtStatus`
- charger `workStatus`
- charger `faultCodes`
- charger `robotProducts` compatibility with robot product
- whether charger is already `VACANT` while robot still reports old charging instruction

## How to Communicate With Hardware

Ask hardware to verify the robot/charger transition rather than asking vaguely whether the robot is broken.

Recommended wording:

`RMS kept retrying GO_SOMEWHERE for robot <robot_id>. During the retry window RMS snapshots show robot online/NORMAL, but the robot kept reporting old rcvdInstr=GO_CHARGING and old receivedCommCount=<old_count>. Please check robot controller, charge-exit, charger/PLC release, and communication frame logs to explain why the robot did not ACK the new commCount until <recovery_time>.`

Ask for:

- robot controller logs around charging exit
- charger / PLC release and occupancy signal logs
- robot communication frame logs containing old and new commCount
- whether the robot received `GO_SOMEWHERE`
- why ACK was delayed until the recovery timestamp

If hardware logs are no longer retained, close the case as an RMS-proven handshake break with hardware-side root cause unconfirmed.

## Temporary Recovery

In this case the task self-recovered when the robot eventually acknowledged the new commCount. General safe recovery options, depending on site SOP:

- wait if production impact is acceptable and robot is online/NORMAL with no blocking fault
- ask hardware to confirm robot is safely detached from charger and not physically blocked
- if stuck persists, use approved robot-side recovery such as controller refresh/reboot or guided re-dispatch, not blind RMS DB modification

Avoid deleting RMS tasks or manually forcing callbacks unless the physical robot state and downstream business impact are confirmed.

## Long-Term Fix

- Extend retention for robot-side, charger-side, PLC, and communication-frame logs for at least the expected support escalation window.
- Add monitoring for "new RMS commCount sent but robot receivedCommCount remains on previous instruction after charging exit".
- Add a charging-exit handshake diagnostic: record charger release signal, robot docking state, robot instruction mode, and last ACKed commCount together.
- Consider product-side alerting when `rcvdInstr=GO_CHARGING` persists after a new non-charging task is assigned and charger is already vacant.

## Future Recognition Rule

If a post-charging robot shows `12001` / `12102` and repeated handshake retry, do not jump to path planning or workstation resource mismatch. First check whether the robot is still reporting the old charging instruction and whether `receivedCommCount` is stuck behind `commCount`.

If yes, classify the RMS break point as:

`task-instruction handshake ACK not returned after charge exit`

Then request hardware-side robot / charger / PLC / frame logs immediately before the seven-day retention window expires.
