# RMS Case

## 1. Issue Summary

- What happened: 1202 工位现场反馈应抓 `D0000F079000000007542`，实际疑似抓到 `D0000F079000000010879`。
- Time range: `2026-05-07 18:47` CST
- Affected object/resource: PP/PLC `1202`，目标货位 `FHJ002351002`，deviceJob `43192965`，gripper task `61937294`
- Site/project: `CN_杭州星巴克`

## 2. Expected Flow

- Normal RMS chain: upstream request -> WTS job/stage -> DMS device job -> DMS gripper task -> Phoebe sends PP command -> PP executes -> PP callback -> DMS/WTS completion
- Expected next step after the last normal event: PP 硬件侧应按 RMS/Phoebe 下发的 `FHJ002351002` 坐标抓取目标箱 `D0000F079000000007542`。

## 3. Findings

- Logs: RMS/Phoebe 链路全程保持目标箱码 `D0000F079000000007542`。API 请求、WTS job/stage、DMS deviceJob、DMS gripper task、Phoebe `GET_AND_SEND`、后续 callback/conveyor move 均未将目标改成 `D0000F079000000010879`。
- DB: 截图中 `t_dms_device_task` 与设备任务明细显示抓取任务 `43192965` / `61937294` 对应 `1202`、`FHJ002351002`、`D0000F079000000007542`。
- Runtime resource/map/config: 日志可见 `FHJ002351002` 属于 `HJ00235 FRONT`，DMS 解析并下发坐标 `(2140,2148) -> (2150,534)`。
- Code: 未进入代码分析；日志和硬件反馈已足够界定为 RMS 侧下发链路正常、硬件侧实际状态证据不足。

## 4. Break Point

- Exact step where the chain stopped or diverged: RMS/Phoebe 下发与回调链路未发现断点。若现场实抓错箱属实，断点在 PP 实际执行 / 货位实物一致性 / 实际箱码识别层，而不是 RMS 任务生成或下发层。

## 5. Root Cause

- Actual cause: 推测结论为硬件/现场实物侧问题，RMS 侧可排除“下发错箱”。硬件同事反馈缺少 `ping` 日志，早期 PP 应该没有该日志，因此无法从硬件侧还原当时 PP 实际状态，不能继续精确证明是错层、偏位还是现场实物放错。
- Visible symptom: 业务上看到“应抓 `7542`，现场反馈抓到 `10879`”，但 RMS 任务与设备任务明细仍显示 `7542` / `FHJ002351002` 正常完成。

## 6. Temporary Recovery

- Safe recovery action: 现场核对 `FHJ002351002` 及相邻层/列实物箱码，确认 `7542` 与 `10879` 的实际摆放位置；按现场 SOP 对齐 WMS/RMS/实物库存，不建议仅凭现场反馈直接改 RMS 任务数据。

## 7. Long-Term Fix

- Code/config/process improvement: 后续建议 PP 侧保留 ping/status 日志，记录实际抓取坐标/层位/提升位置，并尽量增加 BCR 或实际箱码校验，避免 RMS 只能看到任务目标箱码而无法证明实抓箱码。

## 8. Verification

- End-to-end checks after recovery: 已归档到 RMS skill: `references/case-cn-starbucks-1202-pp-wrong-box-no-ping.md`。后续类似问题按“API -> WTS -> DMS -> Phoebe send -> callback”先排除 RMS 下发，再转硬件/实物证据。
