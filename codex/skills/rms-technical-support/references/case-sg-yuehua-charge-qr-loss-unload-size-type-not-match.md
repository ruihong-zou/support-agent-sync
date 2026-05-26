# Case: SG Yuehua charging robots stopped after QR loss and downstream path validation failures

Use this note when a charging incident contains both low-level robot localization faults and RMS path validation failures. The main support risk is mixing up the first physical stop with later dispatch/replan symptoms.

## Case Scope

- Project: SG Yuehua.
- RMS version reported by user: `rs-4.0.9`.
- Site composition: two P40 robots, two RS5-D robots, one P40 charger, one RS5 charger.
- Main symptom: all robots eventually low power or disconnected with purple light, while two robots had already been assigned charging tasks.
- Primary robots:
  - `1511641`, P40, task `200379955`, charger `2`, exeTask `673354`.
  - `5211499`, RS5-D, task `200379956`, charger `1`, exeTask `673355`.

## Confirmed Log Pattern

For the first robot:

1. `1511641` received `GO_CHARGE_YOURSELF` and executable instruction `GO_CHARGING`.
2. First path planning succeeded, the task was sent to the robot, and the robot ACKed the instruction.
3. The robot moved from approximately `[x=4.707,y=11.416]` to approximately `[x=6.46,y=13.114]`.
4. User-supplied fault evidence showed `systemCode=21022` around `2026-05-10 10:23:48.821`; in this project this means "lost more than two ground QR codes".
5. Repeated `DISPATCH_TIMEOUT`, `DefaultPathCheckingStrategy - robot path has not changed`, and `UNLOAD_SIZE_TYPE_NOT_MATCH` messages appeared after the QR-loss fault.

For the second robot:

1. `5211499` received task `200379956` for charger `1`.
2. First path planning succeeded and the robot ACKed `GO_CHARGING`.
3. During execution, RMS repeatedly reported `illegal path for wait robot failed`, `EXCEPTION_FOR_WAITROBOT`, and `UNLOAD_SIZE_TYPE_NOT_MATCH`.
4. Later snapshots showed `5211499` still in `GO_CHARGING`, waiting on `1511641` through `CoverCellStatusValidator`, with `waitRobots=[1511641]` and a wait cell such as `11851325`.

## Support Conclusion

Do not conclude that RMS failed to assign charging tasks. In this pattern, RMS assignment and instruction dispatch are already proven successful.

The stronger break point is:

- `1511641` physically/localization stopped during charge travel after losing ground QR codes.
- `UNLOAD_SIZE_TYPE_NOT_MATCH` is a downstream path validation or recovery constraint that prevents clean replan/continuation, not the first reason `1511641` stopped.
- `5211499` is a downstream affected robot: it was sent to charger `1`, but its route or detour became constrained by `UNLOAD_SIZE_TYPE_NOT_MATCH` and by resources occupied by the stopped/offline `1511641`.

Keep the wording evidence-bounded:

- "RMS already assigned the charge task and the robot ACKed the charge instruction."
- "The first direct stop evidence is low-level QR loss `21022`, not missing RMS dispatch."
- "The second robot did not fail because it was unassigned; it failed to reach the charger because later path validation and occupied-resource checks could not advance."

## Hardware Handoff

Ask hardware or field engineers to inspect the physical/localization chain first:

- Ground QR codes near the first stop point, approximately `[x=6.46,y=13.11]`.
- The early path segment toward wait point `[x=8.627,y=13.115]`.
- Candidate cells around the stop and next path segment, for example `11451325`, `11551325`, `11651325`, `11751325`, `11851325`.
- QR damage, dirt, reflection, tilt, wrong label, coverage by tape/shelf/foreign material, or map-to-physical QR mismatch.
- Robot bottom camera, lens cleanliness, fill light, mount angle, calibration, and low-level localization/odometry logs.

Minimum useful hardware log window:

- Robot `1511641`, `2026-05-10 10:23:40` to `2026-05-10 10:24:10`, including QR read events, localization confidence, camera state, odometry, and any robot-side fault detail for `21022`.

## Map And DB Evidence To Request If Needed

If the customer asks why `UNLOAD_SIZE_TYPE_NOT_MATCH` appears, request map/config evidence instead of guessing from RMS logs alone:

- Cell/map attributes for `11451325`, `11551325`, `11651325`, `11751325`, `11851325`, plus downstream route cells that appear in obstacle maps.
- Charger `1` and charger `2` binding cells, entry points, and supported robot/size/load-height attributes.
- Runtime occupied/allocation resources for the stopped robot and later affected robot.
- Any project-specific configuration for mixed P40/RS5-D walking envelopes, unload size/type checks, load height checks, and static shelf coverage.

## Recovery Guidance

Temporary recovery:

- Safely recover or manually move the stopped robot only after field confirmation.
- Release stale path allocation/occupied cells if RMS still holds resources after physical recovery.
- Re-localize the robot and verify it can pass the early QR segment before sending it back to charging.
- Avoid routing other low-power robots through the affected segment until QR/localization is confirmed.

Long-term fix:

- Repair or replace bad QR markers and verify map-to-ground consistency.
- If `UNLOAD_SIZE_TYPE_NOT_MATCH` persists after physical QR repair, correct map cell attributes, charger entry path attributes, or mixed-model envelope configuration.
- Add a support check that separates "task was not dispatched" from "task dispatched but robot stopped physically and replan later failed".

## Reusable Investigation Steps

1. Search by `robotId`, `taskId`, and `exeTaskId`.
2. Prove whether `GO_CHARGE_YOURSELF` was assigned.
3. Prove whether `GO_CHARGING` exeTask was generated.
4. Prove whether the task instruction was sent and ACKed by `commCount`.
5. Locate the first fault or motion stop after ACK.
6. If `21022` or another low-level robot fault appears before repeated replan errors, treat it as the first stop evidence.
7. Treat later `DISPATCH_TIMEOUT`, `EXCEPTION_FOR_WAITROBOT`, `CoverCellStatusValidator`, and `UNLOAD_SIZE_TYPE_NOT_MATCH` as downstream unless their timestamps precede robot motion/fault.
8. For every additional affected robot, identify whether it is unassigned, not ACKed, waiting on a resource, or blocked by the first stopped robot.
