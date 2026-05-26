# Area stop / safety door reset analysis

## Scope

Use this note when:
- an area stop or emergency stop can be triggered, but cannot be released normally
- field says the safety door was closed, but RMS still cannot clear the area stop
- the workaround is `system pause -> release`
- you need to connect RMS logs, Venus device configuration, controller-door mapping, and field reset actions

## Core rule

Do not stop at "which device triggered the area stop".

For safety-door area-stop issues, split the chain into two independent questions:

1. Is the trigger path correct
2. Is the reset path configured and actually completed

Many cases have a correct trigger device but a missing, wrong, or unfinished reset path.

## Reusable workflow

### 1. Use logs to identify the trigger task and trigger device

Search the incident window for area-stop callbacks such as:
- `ROBOT#NEXTSTOPAREA`
- `ROBOT#STOPAREA`
- `ROBOT#RESETAREA`
- `DEVICE#ROBOTSTOP`

Extract at least:
- local time
- `taskId`
- `deviceInfoId`
- `AREA[x]`
- whether the command is trigger or reset

Judgment:
- if trigger logs exist but `RESETAREA` is missing, do not call it an RMS trigger failure
- first treat it as "trigger succeeded, reset chain missing or incomplete"

Important interpretation:
- DMP callback `deviceInfoId` is the real trigger-side equipment id
- do not confuse it with RMS area object `extProperties.deviceId`, which may only be an internal RMS field

### 2. Cross-check the same task / device / time in Venus

Open:
- `http://172.26.34.52/static/venus`

Use the task id, time, device id, and if available the IP shown in Venus to verify:
- same trigger task
- same device number
- same device event time

Goal:
- prove the RMS log and Venus equipment side are describing the same event

### 3. Check Venus `device_info` configuration

In Venus `device_info`, locate the target area-stop device.

Open `details` and inspect at least:
- `trigger-task`
- `translation`

Key check:
- verify whether the device has a configured reset action such as `RESET`

If trigger exists but reset is not configured, or translation does not include the release path, then the common symptom is:
- area stop can be triggered
- area stop cannot be released from the normal path
- field falls back to `system pause -> release`

### 4. Compare with handover / implementation configuration

Do not trust only one surface.

After finding the Venus-side config, compare it against:
- handover document
- implementation config file
- controller-device mapping sheet

If the handover/config file and Venus actual config do not match:
- classify it as a deployment / implementation configuration mismatch
- contact implementation instead of continuing to blame RMS runtime

### 5. Find the recovery controller and its controlled doors

In Venus, search by:
- `device_type_name = 恢复控制器`
- `device_id = area<area_id>`

This is used to answer:
- which recovery controller manages this area
- how many doors are attached to this area controller

For some projects, one area controller manages multiple safety doors. In that case:
- one unclosed door can block the whole area reset
- do not assume the door touched by the operator is the only relevant one

### 6. Verify door state in the command tool

Open:
- `http://172.26.34.52/venus/tools/command.html`

Search by the relevant door IPs.

Field interpretation used in this case:
- `0` means the door is not closed
- `1` means the door is closed

Use this to determine whether the reset failure is caused by:
- controller config missing reset path
- or a real field condition where at least one door is still open / not fully closed

### 7. Cross-check RMS map monitor

In RMS:
- `地图监控 -> 设备管理`

Check whether the safety door shows a warning icon such as an exclamation mark.

If RMS shows the door in abnormal / unclosed status, that is strong evidence the reset condition is still not satisfied from RMS's point of view.

### 8. Confirm field operation sequence

Do not assume "door closed" equals "reset finished".

For safety-door area-stop cases, confirm whether field actually performed the full sequence:
- close the door
- verify all linked doors are closed
- press the reset / recovery button

Useful field wording:
- closing the door alone is not enough
- the reset button must also be pressed

## Fast decision tree

If:
- trigger log exists
- Venus shows the same device and task
- normal reset log is missing

Then check in this order:

1. Does Venus `device_info` include a valid reset configuration
2. Does the handover / implementation config match Venus
3. Does the area recovery controller manage multiple doors
4. Are all related doors actually closed in the command tool
5. Did field perform the reset-button action, not only door closing

## Typical evidence pattern

Typical trigger-success / reset-failure pattern:
- RMS receives `ROBOT#NEXTSTOPAREA...AREA[x]`
- RMS completes `DEVICE#ROBOTSTOP...AREA[x]`
- no matching `ROBOT#RESETAREA...AREA[x]`
- repeated trigger callbacks or persistent area-stopped state
- workaround by `system pause -> release`

## Recovery

Short-term recovery:
- verify all related doors are closed
- perform the required reset-button action
- if needed, use `system pause -> release` as a temporary workaround

Long-term fix:
- fix Venus `device_info` reset configuration
- align handover/config files with actual deployment
- verify controller-to-door binding and reset logic during implementation handoff

## Future recognition rule

If an area stop can always trigger, but only recovers through `system pause -> release`, first verify the reset path and door state chain before treating it as an RMS area-stop logic defect.
