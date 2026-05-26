# Historical Container-Lattice Residue Customer RCA

Scope: general RMS support rule with one source case from DE Winit / station 305, where a container was already removed from RMS business data but the map/lattice side still displayed a container.

Use this note when:
- A customer asks for root cause, but the related container-lattice binding `create_time` is earlier than the retained logs.
- DB evidence shows a historical binding or lattice occupancy, but logs cannot prove the original write action.
- The symptom is "container removed successfully, but a lattice/map position still shows the container".
- The operator needs a customer-facing RCA that separates confirmed facts from defensible inference.

## Core Rule

Do not claim the exact original creation path when the binding creation time is outside the available log window.

Instead, separate the conclusion into:
- confirmed facts: what DB, screenshots, and available logs prove
- reasonable inference: why the stale binding most likely persisted or was reused
- unavailable evidence: the exact original write path is not traceable without older logs, binlog, audit logs, or a table-level update history
- recovery: clear only the runtime box-lattice / lattice occupancy relationship after confirming no active task can rewrite it

## Interpretation

If `t_chaos_box_lattice` or a similar map/lattice table shows a `create_time` months earlier, treat that timestamp carefully.

Possible meanings:
- It may be the static lattice/map row creation time, not the container binding creation time.
- If the project confirms it is the container-lattice runtime binding creation time, then it proves the binding is historical residue, not a new binding created by the current incident window.
- If logs for that creation month are no longer retained, do not fabricate the original business scenario.

The customer-facing root cause should be:

```text
RMS container/business data was removed, but a historical container-lattice binding still existed on the map/lattice side. The binding creation time is outside the retained log window, so the exact original write action cannot be reconstructed. Available current-window logs only prove that later RMS/WTS/RTS flows reused or continued from this existing binding and did not automatically clear it. Therefore the direct cause is stale historical lattice occupancy / box-lattice relation residue, and the recovery is to clear the runtime lattice status after verifying the physical container and active task state.
```

## Customer RCA Template

Use Chinese when reporting this pattern to the user or customer.

```text
本次问题的直接原因是：RMS 容器/业务数据已经移除，但地图货位侧仍存在历史箱货位绑定关系，导致界面仍显示该货位有箱。

该绑定关系的创建时间早于当前保留日志范围，当前无法通过日志还原最初是哪一次业务流程写入。因此不能准确下结论说该绑定由本次任务新建，只能确认它在本次问题发生前已经存在。

结合当前可用日志/DB，可以判断后续业务流程是在已有绑定关系基础上继续识别或调度该箱，且未触发货位占用关系的自动释放，最终形成“容器已 remove，但货位仍显示有箱”的不一致状态。

恢复方式：现场确认实物容器已不在该货位，且无未完成任务会继续写回该箱货位关系后，通过脚本清理对应货位运行时状态。

预防建议：增加“容器已 remove 但货位仍被占用”的一致性巡检，发现历史残留绑定后及时告警或自动对账处理。
```

## Evidence Handling

When writing the analysis:
- Cite the DB result or screenshot that proves the binding `create_time`.
- Cite current-window logs only for what they actually prove, such as the existing location being referenced, a return-to-cache flow, a station-full allocation failure, or a missing cleanup path.
- Do not cite current-window logs as proof of the historical binding creation if the binding was created earlier.
- If the customer asks "why did the binding exist", answer as a constrained inference: historical residue from an earlier business path, manual/script repair, exception recovery, or prior incomplete state convergence are possible, but the exact origin cannot be confirmed without the older evidence.

## Safe Recovery Boundary

Before clearing a lattice status:
- Verify the physical container is no longer on the lattice.
- Verify there is no active WTS/RTS/RCS task for the container that can rewrite the relation.
- Clear the runtime lattice/box-lattice relationship, not the static lattice/map row.
- Re-query the map/lattice view and container tables after clearing.

If active tasks still exist, cancel or close them according to the operation procedure before clearing the lattice state.
