# CN Starbucks 1202: PP wrong box suspected while RMS target stayed consistent

## Scope

Use this note when:

- A PopPick / PP workstation is reported to have picked the wrong box or wrong layer.
- RMS `warehouseJob`, `deviceJob`, `deviceTask`, Phoebe send logs, and DMS callbacks all show the same expected `containerCode`.
- The field report says the physical picked box was different from the RMS target box.
- Hardware follow-up cannot confirm the real PP state because early PP versions do not have `ping` logs or the needed hardware-side state retention.

## Central Example

- Project: `CN_杭州星巴克`
- Incident: `1202工作站抓取货箱错误_P260507-0032`
- Reported time: `2026-05-07 18:47` CST
- Workstation / PLC: `1202`
- Expected box: `D0000F079000000007542`
- Field-reported wrong box: `D0000F079000000010879`
- Target lattice: `FHJ002351002`
- WTS job: `48400230`
- WTS stage: `56272620`
- Device job: `43192965`
- Gripper task: `61937294`
- Conveyor task: `61937310`

## Evidence Boundary

RMS and Phoebe logs prove that RMS did not change the target box during task generation, device-task composition, device command sending, or callback convergence.

Confirmed by available RMS/Phoebe evidence:

- API request was `DELIVER_BOX / GO_FETCH` for `boxCode=D0000F079000000007542`, `parkIds=["1202"]`.
- WTS created job `48400230` and stage `56272620` for `D0000F079000000007542`.
- DMS created device job `43192965` for `D0000F079000000007542`, start lattice `FHJ002351002`.
- DMS composed gripper task `61937294` with start position `HJ00235 / FRONT / FHJ002351002`, coordinate `(2140,2148)`, and target box `D0000F079000000007542`.
- Phoebe sent `GET_AND_SEND` to `deviceNO=1202` with the same box code and coordinate.
- Device status callbacks for the same sequence reported normal phases: start, arrived fetch position, box fetched, arrived return position, completed.
- Final DMS callback and conveyor move still carried `D0000F079000000007542`.

Not proven by available evidence:

- The actual physical box held by the gripper at the moment of pickup.
- Whether PP physically grabbed the lower layer while RMS intended `FHJ002351002`.
- Whether the wrong box came from physical misplacement, layer/coordinate deviation, PP execution issue, or a missing hardware-side state transition.

Hardware follow-up for this case:

- "缺少 ping 日志没法看到当时 PP 实际状态。"
- "早期的 PP 应该没有 ping 这个日志。"

Therefore, record the hardware-side cause as a constrained inference, not a fully confirmed hardware RCA.

## Expected Chain

`upstream request -> WTS job/stage generation -> DMS device job -> DMS gripper task composition -> Phoebe sends PP command -> PP executes grab -> PP callback -> DMS/WTS state convergence`

## Actual Chain

1. Upstream requested `D0000F079000000007542` at park `1202`.
2. RMS/WTS generated a `GO_FETCH` stage for the same box.
3. DMS generated a PopPick device job and a gripper task for `FHJ002351002`.
4. Phoebe sent the `GET_AND_SEND` command to PP `1202` with the same target box and coordinates.
5. PP callback phases completed successfully from the RMS view.
6. Field feedback said the physical picked box was `D0000F079000000010879`.
7. Hardware could not reconstruct PP's real-time state because the needed `ping` logs were absent in this early PP setup.

## Break Point

The RMS evidence chain does not break before command sending or callback convergence.

Classify the break as:

`after RMS/Phoebe command send, inside physical PP execution / hardware state / physical inventory consistency`

Do not classify this as an RMS target-box generation error unless logs show RMS creating or sending the wrong `containerCode`.

## Probable Root Cause

High-probability inferred cause:

`The RMS task target remained D0000F079000000007542 and the command was sent to PP 1202 for FHJ002351002. If the site indeed picked D0000F079000000010879, the likely cause is outside RMS task generation: physical box placement inconsistency, PP layer/coordinate execution deviation, or missing hardware-side actual-box validation. Because PP ping/state logs are unavailable, the exact hardware-side trigger cannot be proven from retained evidence.`

Use careful wording:

- "RMS 侧可以排除下发错箱。"
- "现场实抓错箱如果属实，问题更偏设备执行层或货位实物一致性。"
- "由于缺少当时 PP ping / 硬件状态日志，无法证明设备侧具体是错层、偏位还是实物摆放错误。"

Avoid overclaiming:

- Do not say PP definitely grabbed the wrong layer unless hardware video/log proves it.
- Do not say `D0000F079000000010879` was at layer 1 unless DB, BCR, or field inventory confirms it.
- Do not use RMS callback `containerCode` as proof of the actual physical picked box; it can be the task target carried through callback handling.

## Evidence Pattern

Useful RMS/Phoebe anchors:

- `RobotTaskRequestMsg`
- `boxCode`
- `parkIds`
- `WarehouseJobPool`
- `addJobStage`
- `deviceJobId`
- `DeviceJobAssignResult`
- `DeviceTaskAssignData`
- `GRIPPER_GET_AND_PUT`
- `PopPickGetAndSendRequest`
- `GET_AND_SEND`
- `sequenceId`
- `STATUS_FINISH_PICK_UP_BOX_TO_FORK`
- `STATUS_COMPLETED_INSTRUCTION`
- `DTS-JOB-finish-<deviceJobId>`

Minimum timeline to close the RMS side:

- API request target box and park.
- WTS job/stage target box.
- DMS device job target box and lattice.
- DMS gripper task start lattice and coordinates.
- Phoebe outbound command box code, device number, coordinates, and sequence id.
- Device ACK and callback phases for the same sequence id.
- Final DMS/WTS completion still using the same target box.

## Hardware Evidence Request

Ask hardware for:

- PP / PLC execution logs around the exact command time.
- PP ping / status snapshots if available.
- Gripper actual coordinate, layer, and fork/hoist position during pickup.
- BCR / actual scanned box code before or after pickup.
- Video or local device trace proving whether the grab was at the intended layer.

Recommended wording:

```text
RMS 侧已确认当时任务、设备任务、Phoebe 下发和回调链路里目标箱码一直是 <expected_box>，下发到 PP <park_id> 的取箱位置是 <lattice>/<coordinate>。请硬件侧重点查 PP/PLC 在 <time_window> 的实际执行位置、层位、夹爪/提升坐标、BCR/实际箱码识别。如果缺少 PP ping 或状态日志，请明确说明无法还原当时 PP 实际状态。
```

## Temporary Recovery

- Recheck the physical box at the target lattice and adjacent layer/column lattices.
- Verify whether the wrong box is currently bound to a different lattice in WMS/RMS/field inventory.
- If production needs immediate recovery, correct physical placement first, then align RMS/WMS box-lattice state according to site SOP.
- Do not repair RMS DB merely because the physical picked box was wrong; first prove whether RMS state or field placement is wrong.

## Long-Term Fix

- Add or enable PP ping / status retention covering at least the support escalation window.
- Record actual PP execution coordinates and hoist/fork positions with the device command sequence id.
- If possible, add BCR or actual-box validation before box-arrived / conveyor move convergence.
- Add a mismatch alert when target `containerCode` differs from actual scanned/recognized box code.

## Future Recognition Rule

When a user reports "RMS wanted box A but PP picked box B":

1. First prove the RMS chain by tracing target box across API, WTS, DMS, Phoebe send, and callbacks.
2. If the target box remains A throughout RMS/Phoebe, close RMS task generation as normal.
3. Treat the remaining issue as physical inventory / PP hardware execution / actual-box validation.
4. Request hardware logs immediately, especially PP ping/status, command sequence id, actual coordinates, and BCR.
5. If early PP has no ping logs, mark hardware-side root cause as inferred and evidence-limited.
