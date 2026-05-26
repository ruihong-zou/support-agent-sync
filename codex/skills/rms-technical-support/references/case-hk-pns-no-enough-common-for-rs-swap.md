# HK PNS: NO_ENOUGH_COMMON_FOR_RS_SWAP blocks RS stage after normal P40 relay

## Scope

Use this note when:
- the project is `HK PNS`
- a user says robots are idle and not executing a box move
- the target is a fixed lattice such as `01303403`
- logs show the first P40 stage ran, but the follow-up RS stage never allocated
- `NO_ENOUGH_COMMON_FOR_RS_SWAP` appears in RTS trace or poller output

## Central Example

- Time: `2026-04-11 20:28` around
- Box: `110004992`
- Requested target lattice: `01303403`
- Field symptom: robot looked idle and did not continue the box move
- Final confirmed cause: RS common swap resource was insufficient; adjusting `job.rsp.ctl.rts.reservedSwapCommonLatticeNum` from `6` to `2` restored execution

## What Actually Happened

### 1. Request creation

The move-box request was created for `110004992 -> 01303403`.

Key evidence:
- `MOVE_BOX` / `boxCode=110004992` / `latticeCode=01303403`
- `allowSwapDest=false`
- `allowChangePlacement=false`

## 2. P40 stage was normal

The first box robot job was the P40 adjust stage, not the RS shelf-return stage.

Typical evidence:
- `jobOprScene=GO_RETURN_BOX_ADJUST_P40`
- `specialDestLaneId=2300`
- P40 allocates successfully
- box is moved to a transfer lattice such as `2190235001`

This means the visible symptom is not "no robot took the task at all". The P40 part already ran.

## 3. RS stage was the real break point

After the P40 relay finished, the next RS job was created for the final target lattice, but it never allocated.

Typical evidence:
- `jobOprScene=GO_RETURN_BOX_ADJUST_RS`
- `resourceReady=false`
- `allocRId=null`
- `unAllocationMessage=NO_ENOUGH_COMMON_FOR_RS_SWAP`

This is the exact break point:

`P40 relay completed -> RS return-to-target job created -> RS allocation blocked by common swap resource shortage`

## Why "there seemed to be free cache space" did not fix it

Do not assume that any visibly empty cache lattice is eligible.

First verify:
- whether the job was fixed to one lane using `specialDestLaneId` or `optionalDestLaneId`
- whether `allowChangePlacement=false`
- whether `allowSwapDest=false`
- whether the allegedly free lattice was actually empty at the incident time

In the example case, the target flow was constrained and RMS could not freely switch the box to another lane just because another cache position looked available on site.

## Runtime signs to look for

When the RS stage is blocked by common swap shortage, the lane refresh logs often show:
- very low `comEmptyRate`
- non-zero `exeRsUpCount`
- non-zero `laneRsTaskDemand`

These signs are stronger than "some shelf looked empty" because they reflect the scheduler's actual lane-level resource model.

## Parameter angle

In this project, the confirmed recovery was:

- old value: `job.rsp.ctl.rts.reservedSwapCommonLatticeNum=6`
- new value: `job.rsp.ctl.rts.reservedSwapCommonLatticeNum=2`

Interpretation:
- reserved swap common protection was too conservative for the live lane situation
- RMS kept too many common lattices reserved and would not release enough effective RS swap capacity
- lowering the reservation threshold allowed the RS job to allocate and continue

## Support wording

Recommended wording:

`The visible symptom is that robots looked idle, but the actual break point was the RS stage after the normal P40 relay. The RS job remained unallocated with NO_ENOUGH_COMMON_FOR_RS_SWAP. In this case the reservation threshold for swap common lattices was too conservative, and reducing job.rsp.ctl.rts.reservedSwapCommonLatticeNum from 6 to 2 restored execution.`

## What to check next time

1. Confirm whether the first P40 relay already executed.
2. Find the first RS job after transfer and check `resourceReady` and `allocRId`.
3. Search for `NO_ENOUGH_COMMON_FOR_RS_SWAP`.
4. Check lane refresh logs for `comEmptyRate`, `exeRsUpCount`, and `laneRsTaskDemand`.
5. Check whether the task was fixed to one lane or placement.
6. If the project uses reserved swap common control, verify `job.rsp.ctl.rts.reservedSwapCommonLatticeNum`.

## Recovery vs Root Cause

- Temporary recovery:
  - lower the reserved swap common threshold if confirmed safe for the site
  - or recreate the task when the target lane pressure is reduced

- Root cause:
  - RS common swap resource reservation was too strict for the actual live resource situation

