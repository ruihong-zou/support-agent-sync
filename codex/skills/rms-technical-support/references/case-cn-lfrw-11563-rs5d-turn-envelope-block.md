# CN LFRW: RS5-D turn envelope near station exit blocked by adjacent station robot

## Scope

Use this note when:
- the project is `CN_LFRW` / Langfang Renwei
- the incident mentions robot `5211563` or `5211549`
- logs show `DISPATCH_TIMEOUT`, `notificationShelfBlocked`, `allocatedStatus=OCCUPIED`, `waitRobotIds=[...]`, or `disableArea=POLYGON (...)`
- a robot cannot leave a station or cannot pass a turn cell even though the center point looks visually available
- the user asks why one RS robot affects another robot's path at a neighboring station cell

## Central Example

- Incident title: `[Langfang Renwei] 11563 robot path conflict`
- Date: `2026-03-11`
- Blocked robot: `5211563`
- Blocking / influencing robot: `5211549`
- Warehouse job: `213025376`
- Robot task: `210174655`
- ExeTask: `13801311`
- Affected box: `X010666`
- Blocked robot target lattice: `03408605`
- `5211563` first return target point: `[z=1, x=59.627, y=72.417]`
- `5211549` station cell: `13401025`, around `[z=1, x=63.017, y=7.625]`

## Confirmed Root Cause

The confirmed cause was not that `5211549` physically occupied the center of `5211563`'s next path point.

The cause was RCS turn-envelope judgment for an RS5-D robot near the station exit. The turn envelope of `5211563` at/near the point around `x=61.427, y=7.625` was constrained by the neighboring station robot `5211549` at about `x=63.017, y=7.625`.

User-confirmed geometry:

```text
5211563 turn-related point x = 61.427
5211549 station position x = 63.017
distance = 63.017 - 61.427 = 1.59 m

RS5-D length = 1490 mm = 1.49 m
envelope margin calculation used by the final analysis:
1.49 + 0.05 + 0.05 = 1.59 m
```

Because the distance equaled the effective envelope threshold, RCS judged that `5211549` affected `5211563`'s turning/dispatch envelope. This explains why the point that looked available on the map was still not legally dispatchable.

Important wording:

- Do not say "`5211549` occupied `13351025`" unless a log says that exact cell was occupied.
- Say "`5211549` stayed in the adjacent station cell `13401025`, and RCS turn-envelope / `disableArea` judgment made `5211563` wait for `5211549`."
- Do not invent a generic "safety envelope rule" without the DB/config values or RCS snapshot fields.

## Evidence Pattern

For `5211563`:

- first `GO_RETURN_BOX` planning succeeded from station exit toward lattice `03408605`
- later realtime replan failed with `planReason:DISPATCH_TIMEOUT`
- RCS reported `notificationShelfBlocked`
- RTS received obstacle handling messages naming `5211549`
- runtime snapshots showed:
  - `allocatedStatus=OCCUPIED`
  - `waitRobotIds=[5211549]`
  - `disableArea=POLYGON (...)`

For `5211549`:

- it was intentionally assigned to station `32`
- job was `GO_NEXT_TO_STATION`
- destination cell was `13401025`
- `doneAction=WAIT`
- after arrival it stayed in `STAYING_STATION`
- later, WTS sent a `GO_RETURN` update for warehouse job `213025342`
- RTS then switched `5211549` from `STAYING_STATION` to `RETURNING`

## Investigation Timeline And Support Conclusions

Use this condensed timeline when reconstructing similar cases.

### 5211563 main flow

- `14:41:37`: warehouse job `213025376` was added for box `X010666`.
- `14:41:38`: job `213025376` was assigned to robot `5211563`.
- `14:41:48`: `GO_FETCH_ONLY` completed.
- `14:43:30`: job switched to `GO_RETURN_LEAVE_STATION`; RTS composed robot task `210174655`, action `GO_RETURN`, target lattice `03408605`.
- `14:43:31`: first path plan for `GO_RETURN_BOX` succeeded.
- `14:43:48`: realtime replanning failed with `DISPATCH_TIMEOUT`, empty path, and then `notificationShelfBlocked`.
- RCS/RTS obstacle handling named `5211549` as the robot to wait for / move away.
- Later runtime snapshots for `5211563` showed `allocatedStatus=OCCUPIED`, `waitRobotIds=[5211549]`, and `disableArea=POLYGON (...)`.

### 5211549 main flow

- `14:40:34`: RTS created job `213025343`, `GO_NEXT_TO_STATION`, `destStationId=32`, `destCellCodes=[13401025]`, `doneAction=WAIT`.
- `14:40:35`: job was assigned to robot `5211549`.
- `14:41:48`: `5211549` arrived / became ready at station `32`.
- After arrival, `5211549` stayed in `STAYING_STATION`; early composition failed with `NO_BOX_ON_LOAD`.
- Around `15:00`, `5211549` was still stopped at station cell `13401025`, with ready/executing station jobs but no active task/exeTask.
- `15:09:35`: external API added/fetched box `X001241` for warehouse task `213025342`; `5211549` performed an in-place station fetch.
- `15:09:54`: external API sent `GO_RETURN` for warehouse task `213025342`; WTS created return stages for the boxes on `5211549`; RTS switched the robot to `RETURNING` and pushed `GO_RETURN` task `210175772`.

## Reusable Q&A From This Case

### Why was 5211549 there?

Because RTS intentionally sent it to station `32` with `GO_NEXT_TO_STATION`, destination cell `13401025`, and `doneAction=WAIT`. It was not randomly stuck there.

Support wording:

`5211549 was a station-resident robot at station 32. The logs show it was explicitly sent to cell 13401025 and told to wait there.`

### Why did 5211549 not leave immediately when 5211563 was blocked?

The obstacle messages only prove that RCS/RTS tried obstacle handling. They do not prove that a real movement task was generated for `5211549`.

In this case, `5211549` remained under station business control. It only left after WTS issued `GO_RETURN` for warehouse task `213025342` and RTS composed return tasks.

Support wording:

`The obstacle-relief message was not the command that made 5211549 leave. The actual leaving chain was WTS GO_RETURN -> RTS update -> RTS switch to RETURNING -> RCS GO_RETURN_BOX task.`

### Why did 5211563 not simply bypass?

Because the failed point was a station-exit / turn-envelope constraint, not just a normal center-point route choice. RCS marked an occupied/disabled geometry and waited for `5211549`.

Support wording:

`A visible free point on the map is not enough. RCS dispatch checks the robot model and turn envelope. Here the adjacent stationed robot fell exactly on the effective RS5-D envelope threshold, so the planner treated the movement as blocked.`

### Did 5211549 occupy 5211563's point?

No. Do not describe it that way.

`5211549` was around `13401025` / `[z=1, x=63.017, y=7.625]`. The point the user highlighted for `5211563` was around `[z=1, x=61.427, y=7.625]`.

Correct wording:

`5211549 did not occupy the center of the highlighted point. It affected 5211563 through the RS5-D turn envelope / disableArea judgment.`

### Who told WTS to return 5211549?

Athena logs show only the HTTP API source:

- remote address: `192.168.128.2:41088`
- request id: `1abe317d-c779-4a39-b617-0d7901dfb792`
- request body: `{"destAreaId":666,"instruction":"GO_RETURN","taskId":213025342}`
- request user field: `admin`
- channel: `geekCode_geekWarehouseCode_001`

Do not claim a human user or external system name from Athena logs alone. Confirm the caller by checking the upstream machine or gateway logs with the request id.

## Evidence Lines To Search

Use these terms before reading large windows:

```text
5211563
5211549
213025376
210174655
13801311
213025343
213025342
213026565
210175772
X010666
X001241
13401025
03408605
disableArea=POLYGON
waitRobotIds=[5211549]
allocatedStatus=OCCUPIED
notificationShelfBlocked
RobotTaskUpdateRequestMsg
1abe317d-c779-4a39-b617-0d7901dfb792
```

Representative log anchors from the original issue package:

- `5211549` was assigned to station `32` wait cell `13401025`: `athena-2026-03-11-14-02.log`, around line `246520`.
- `5211549` arrived and stayed at station `32`: `athena-2026-03-11-14-02.log`, around lines `262768-262797`.
- `5211563` returned from station and first path succeeded: `athena-2026-03-11-14-02.log`, around line `286400`.
- `5211563` replanning failed and obstacle handling named `5211549`: `athena-2026-03-11-14-02.log`, around lines `290383-290389`.
- `5211563` snapshot showed `allocatedStatus=OCCUPIED`, `waitRobotIds=[5211549]`, and `disableArea=POLYGON`: `athena-2026-03-11-15-01.log`, around lines `52696` and `120076`.
- HTTP API sent `GO_RETURN` for task `213025342`: `athena-2026-03-11-15-01.log`, around line `136815`.
- WTS created `GO_RETURN` stage `12532924` for `X001241`: `athena-2026-03-11-15-01.log`, around line `136834`.
- RTS switched `5211549` to `RETURNING`: `athena-2026-03-11-15-01.log`, around line `137144`.
- RTS pushed `GO_RETURN` task `210175772` to RCS: `athena-2026-03-11-15-01.log`, around line `137154`.

## Mistakes To Avoid

- Do not say "safety envelope rule" without tying it to concrete RCS evidence such as `disableArea=POLYGON`, robot model dimensions, or effective error distances.
- Do not say `5211549` occupied `13351025`; the confirmed station cell was `13401025`.
- Do not say `5211549` left because of the `5211563` obstacle-relief request; it left after WTS sent `GO_RETURN`.
- Do not say `192.168.128.2` is WMS or a human workstation unless external evidence proves it.
- Do not ignore the discrepancy between `forward_error_distance=0.02` and the final field calculation using two `0.05` margins. Re-check version-specific field semantics before applying the mitigation elsewhere.

## Upstream Command Chain For 5211549 Leaving

The later `RETURNING` transition was not caused by the obstacle-move request from `5211563`.

Direct chain from logs:

1. Athena API received an HTTP `RobotTaskUpdateRequestMsg`:
   - remote address: `192.168.128.2:41088`
   - request id: `1abe317d-c779-4a39-b617-0d7901dfb792`
   - body: `{"destAreaId":666,"instruction":"GO_RETURN","taskId":213025342}`
2. WTS created `GO_RETURN` stages for boxes on `5211549`, including:
   - `X015213`, stage `12532922`
   - `X033660`, stage `12532923`
   - `X001241`, stage `12532924`
3. WTS called RTS with `RobotJobUpdateData`, `updateSource=WTS`, `jobOprScene=GO_RETURN_LEAVE_STATION`.
4. RTS `BoxRobotRtsContext.switchBoxRobotPhase` switched `5211549` from `STAYING_STATION` to `RETURNING`.
5. RTS `BoxRobotJobPollingTask.publishTask` pushed `GO_RETURN` task `210175772` for `X001241` to RCS.

Do not claim the human operator or upstream system name from Athena logs alone. The log only proves the HTTP source IP and request metadata. To identify the real external caller, check the caller at `192.168.128.2` or gateway logs by request id.

## DB / Config Evidence

The final investigation used chassis model data:

```sql
select length, diameter, forward_error_distance, side_error_distance
from t_chaos_robot_chassis_model
where name = 'RS5-D';
```

User-provided result:

```text
length = 1490
diameter = 1490
forward_error_distance = 0.02
side_error_distance = 0.05
```

The final field calculation used two `0.05 m` margins:

```text
1.49 + 0.05 + 0.05 = 1.59
```

Therefore, before reusing the mitigation, verify the exact field semantics and the actual effective values in the target version/config. Do not blindly assume which DB column supplies each envelope margin if the copied SQL result and the calculation appear inconsistent.

## Mitigation Recorded From This Case

User-provided mitigation:

```text
modify t_chaos_robot_chassis_model.forward_error_distance to 0.04
```

Apply this only after confirming:

- the value is the intended value for the running RCS version
- units are meters
- the change is applied to the effective chassis model used by RS5-D
- RCS/config cache is refreshed as required by the deployment
- regression testing confirms that turn clearance remains safe and path conflicts decrease

## Reuse Rule

When a user says "there is still one point that can be walked through" near a station exit, do not treat center-point availability as sufficient.

Check:

- robot model dimensions in `t_chaos_robot_chassis_model`
- effective forward/side error distances
- current robot positions and station cells
- `waitRobotIds`
- `disableArea=POLYGON`
- `allocatedStatus=OCCUPIED`
- whether the path point is a turn/transition point rather than a simple straight pass-through point

Support wording:

`The point center may look available, but RCS dispatch uses the robot model and turn envelope, not only center-point distance. In this case, the RS5-D envelope threshold matched the distance between 5211563's turn point and 5211549's station position, so RCS legally blocked 5211563 and marked it waiting for 5211549.`
