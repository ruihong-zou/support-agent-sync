# RMS Problem Router

Use this reference to quickly choose log anchors and evidence for common RMS support symptoms. It should not replace case-specific reasoning.

## Task Not Generated

Start with:

- upstream/WTS request id
- container, shelf, station, warehouse job id
- task generation logs
- scheduler/consumer logs
- unfinished historical job for the same object

Common break points:

- generation condition not met
- upstream object filtered
- mapping or config missing
- previous unfinished task blocks current generation

## Task Assigned But Robot Not Moving

Start with:

- robot id
- robot job id
- task id / exeTaskId
- dispatch send log
- path planning result
- queue/elevator/resource waiting status
- robot state snapshots around assignment

Common break points:

- assignment succeeded but no command sent
- command sent but robot disconnected or did not ack
- path/resource dependency not satisfied
- robot waiting on queue, elevator, endpoint, or single-lane resource

## Path Planning Failure

Start with:

- failed time and failed reason
- start cell, target cell, endpoint
- path points, `pathCost=2147483647`, `PATH_NOT_CONNECTED`
- blocked robots, occupancy, `notificationRobotBlocked`
- map connectivity and restrictions

Common break points:

- endpoint not connected
- robot rotated or positioned so current pose cannot reach next path
- temporary occupancy or invisible abnormal envelope
- wrong destination cell or QR/cell mismatch
- robot type or routing restriction

## Queue / Station Blockage

Start with:

- station id
- queue site / lane / cell
- object the station is waiting for
- queued robots and related job ids
- resource lock and release state

Common break points:

- previous object not logically closed
- queue resource full or stale
- robot parked in the wrong lane
- downstream callback missing

## Elevator Allocation Failure

Start with:

- elevator id
- requesting robot id
- `allocateRobotId`
- floor queue occupancy
- prior robot that should have released elevator

Common break points:

- elevator still owned by historical robot
- floor queue saturated
- cross-floor job dependency not complete
- timeout cleanup did not release ownership

## Callback / State Mismatch

Start with:

- callback send log
- callback receive log
- persisted callback row
- business update after callback
- idempotency and duplicate handling logs

Common break points:

- physical execution completed but logical closure failed
- callback received but business update failed
- upstream canceled while RMS still holds active state
- duplicate callback skipped the expected update

## FINISH / Compensation Residue

Start with:

- `warehouseJobId`
- `containerCode`
- exact `FINISH` request time
- related `robotJobId`
- first `SELF_COMPENSATE GO_RETURN` stage id and create time
- first `GO_RETURN ... JobFinished` log

Common break points:

- external or manual `FINISH` sent while the job is still executing
- RTS rewrites `FINISH` to `CANCEL`
- WTS creates `SELF_COMPENSATE GO_RETURN`
- parent `warehouseJob` still becomes `COMPLETED`
- compensation stage remains `NEW` and can no longer be composed

Read:

- `references/case-finish-compensate-go-return-residue.md`

## RS / Single-Lane / Common-Lattice Issues

Start with:

- RS robot ids
- target lane/cell
- dependency job ids
- `waitRobotIds`, `BLOCK_BY_SINGLE_LANE`, `No Feasible Robot Match`
- common lattice config and reserved common lattice count

Common break points:

- one RS robot repeatedly works in a single-lane controlled section
- dependency job cannot finish, so main job stays unallocatable
- common lattice reserved count too high, causing `NO ENOUGH COMMON FOR RS SWAP`

## Robot Disconnect / Control Mismatch

Start with:

- robot id
- bind/add channel logs
- remove/close/disconnected logs
- control table task sequence
- RMS exeTask and instruction state
- nearby cell/position pattern if repeated robots disconnect in one area

Common break points:

- network/channel closed after a successful bind
- hardware or network layer disconnect, not necessarily RMS dispatch
- control table sequence differs from RMS exeTask because RCS moved to next execution segment
