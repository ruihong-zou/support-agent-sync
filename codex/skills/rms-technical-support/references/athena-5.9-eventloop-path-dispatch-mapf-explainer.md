# Athena 5.9 EventLoop / Path Dispatch / MAPF Explainer

Use this note when:

- the user asks how RMS or Athena can coordinate large robot fleets
- the user asks what `main eventLoop`, `rcs-eventLoop`, and `robot eventLoop` each do
- the user asks how path dispatch, MAPF, and path planning are connected
- the user asks what "time-space coordination allocation" really means
- the user asks why the same robot can involve both `rcs-eventLoop` and `robot.eventLoop()`
- the user asks why `bestAllocate(...)` validates again after an earlier conflict check

This note is a code-backed explanation baseline for Athena `5.9.x`. Prefer project code when available.

## 1. One-sentence mental model

Athena does not solve "5000 robots as one giant problem". It continuously decomposes the problem into:

- layer-level problems: `WTS -> RTS -> RCS`
- runtime sharding problems: `event loop` ownership
- space problems: floor or group-level path dispatch
- change problems: only recompute affected robots
- algorithm-stage problems: dispatch coordination -> MAPF allocation -> single-robot path planning

## 2. System decomposition

### 2.1 WTS / RTS / RCS

- `WTS`: warehouse-level business tasks
- `RTS`: robot-job composition and per-robot orchestration
- `RCS`: path dispatch, runtime coordination, instruction application

Useful explanation rule:

- WTS decides what warehouse work should happen
- RTS decides what one robot should do next
- RCS decides how that robot can move safely and how the result is applied

### 2.2 Why Athena scales

The system scales because it avoids:

- one global full-warehouse plan every cycle
- one thread per robot
- one algorithm doing every job from business allocation to low-level path

## 3. EventLoop architecture

## 3.1 Main `eventLoop`

Main role:

- warehouse-level event bus
- central serialized execution context for warehouse-wide events
- sub-event-loop dispatcher
- scheduler for warehouse-level polling tasks

Do not describe it as the robot shard executor. It is closer to a "warehouse control desk".

## 3.2 `rcs-eventLoop`

Main role:

- RCS module public event thread
- host for RCS listeners and message consumers
- host for RCS polling tasks
- module-level request/reply lane

Use this wording:

- main `eventLoop` is the warehouse bus
- `rcs-eventLoop` is the RCS module bus

## 3.3 `robot eventLoop`

Main role:

- per-robot runtime shard lane
- fixed execution lane for robot-instance immediate events
- stable ordering point for robot-local apply or publish actions

Routing rule:

- the robot binds to `robotId % workerSize`
- the robot is bound at creation time
- the worker count is configured or derived from CPU count, capped at `32`

Useful explanation rule:

- not `5000 robots = 5000 threads`
- instead `5000 robot states -> dozens of robot shards`

## 3.4 Why one robot can touch two loops

Do not say the robot has two competing brains.

Better explanation:

- `robot.eventLoop()` handles robot-instance immediate work
- `rcs-eventLoop()` handles RCS module orchestration, polling, and request/reply style work

This is a lane split, not a duplication of responsibility.

## 4. Polling and path dispatch

## 4.1 Polling trigger

Path dispatch is triggered by `RobotPathDispatchingPollingTask`, normally scheduled on `rcs-eventLoop`.

Useful support rule:

- polling is periodic, not arbitrary
- if the previous path-dispatch future is not done, the next round is skipped
- this is anti-pileup protection, not a failure by itself

## 4.2 Heavy computation does not stay on the loop

Explain this distinction clearly:

- `eventLoop` triggers and schedules
- `RcsDispatchForkJoinPool` performs heavy path-dispatch computation

This avoids blocking the loop with expensive MAPF or planning work.

## 5. Space grouping and context layers

## 5.1 What "space grouping" really groups

It does not group:

- threads
- jobs
- API requests

It groups:

- the current round's path-dispatch robot contexts

In current Athena `5.9.x`, the clearest visible grouping key is `floorId`.

Useful explanation:

- floor 1 robots form one path-dispatch group
- floor 2 robots form another path-dispatch group
- path conflicts are mainly coordinated inside shared space groups rather than across the entire warehouse at once

## 5.2 Two context layers

Do not mix these two layers:

### Layer A: path-dispatch robot context

Purpose:

- represent the current robot state for dispatch logic
- hold task/path/allocation progress information
- be collected into `RobotDispatchContextGroup`

### Layer B: MAPF algorithm context

Purpose:

- translate dispatch-side robot context into direct algorithm input
- feed MAPF with robot position, path, reservation, and coverage-related data

Important clarification:

- "less than 100 serial, greater than or equal to 100 parallel" refers to building MAPF algorithm contexts, not to building the outer dispatch group

## 6. Recompute rules

Athena avoids full recomputation with several gates:

1. if the previous dispatch round is still running, skip the new round
2. if the space-time reserve table is still usable, prefer reuse
3. only request a fresh MAPF solve when the change ratio is large enough, or when the group is small and any change matters
4. in path planning, only plan `needPlanContexts`

Useful support wording:

- the system does not recalculate because "something changed"
- it recalculates when the change is significant enough to justify the cost

## 7. Three algorithm stages

Do not explain path logic as one giant algorithm. Use three stages:

### 7.1 Dispatch coordination stage

Question answered:

- how should this group of robots be coordinated this round

This is closer to traffic organization than to final route generation.

### 7.2 MAPF time-space coordination stage

Question answered:

- for these robots, which path resources and time windows can be allocated safely right now

This is not the final full route. It is closer to "who can move, how far, and who must wait".

### 7.3 Path planning stage

Question answered:

- for the robots that truly need replanning, what exact route should each robot take

This stage only applies to `needPlanContexts`.

## 8. What time-space coordination allocation means

Use this exact interpretation:

- it is not task assignment
- it is not full final path generation
- it is allocation of this round's safe movement rights

The result answers:

- which segments the robot may safely occupy this round
- how far along the path it may advance
- which coverage or single-lane resources it now owns
- whether it must wait, follow another robot, or stop

Good concise wording:

- "time-space coordination allocation" means giving each robot a safe path-right window for this round

## 9. `bestAllocate(...)` and `secondAllocate(...)`

## 9.1 What is being allocated

Not:

- business jobs
- robots
- stations

Instead allocate:

- path segments
- new path segments for this round
- allocation progress index
- coverage ownership
- single-lane ownership
- wait/follow relationships

## 9.2 `bestAllocate(...)`

Purpose:

- first-pass main allocation for the normal case

Mental model:

1. do a parallel optimistic validation pass
2. then do serial actual allocation and commitment

## 9.3 `secondAllocate(...)`

Purpose:

- rescue pass for robots that did not get meaningful new allocation in the first pass

Do not describe it as a brand-new allocation type. It is a second-pass repair of the same kind of movement-right allocation.

## 10. Why validation happens again inside `bestAllocate(...)`

This is one of the easiest points to misunderstand.

Use this explanation:

- the earlier validation is a parallel precheck on a shared old snapshot
- the later validation inside actual allocation is a serial commit-time recheck

Why needed:

- during parallel precheck, two robots may both appear able to take the same narrow resource
- once the first robot truly commits that resource, the second robot must be rechecked against the new live state

Good concise wording:

- first check is "can this probably work"
- second check is "can this still work after previous robots already occupied resources"

## 11. Segment result vocabulary

When explaining result fields, keep these distinctions:

- `validatedSegments`: candidate segments that passed validation but are not yet final committed allocation
- `allocatedSegments`: segments the robot currently owns after the round
- `newAllocateSegments`: newly granted segments in this round
- `allocateIndex`: how far the robot is currently allowed to advance on the path

## 12. Apply phase

The algorithm result is not complete until it is applied.

Useful explanation:

- group results are merged
- each robot result enters the unified apply flow
- the actual apply event is published onto that robot's `robot.eventLoop()`

Also explain these guards when needed:

- `WAIT_FOR_APPLY_RESULT` means the previous apply is still in flight
- an unfinished apply future prevents new apply pressure from piling up

## 13. Frequently useful support phrasing

When the user asks why a robot is not moving:

- "The visible symptom is the robot not moving, but the actual break point may be in resource/path allocation rather than in the robot itself."

When the user asks whether Athena recalculates everything:

- "Athena is designed to avoid full-warehouse recomputation. It groups by shared space, reuses reservations when possible, and only replans robots that actually need replanning."

When the user asks what MAPF is doing:

- "MAPF here is mainly coordinating safe time-space movement rights for a robot group, not generating one giant global final route from scratch every cycle."

When the user asks about `bestAllocate(...)` rechecking:

- "The first pass is a parallel optimistic precheck. The second pass is the real commit-time validation after previous robots have already changed the occupancy state."
