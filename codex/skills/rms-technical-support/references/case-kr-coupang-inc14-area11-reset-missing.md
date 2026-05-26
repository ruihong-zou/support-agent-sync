# Case: KR Coupang INC14 7F area11 stop can trigger but cannot reset normally

## Scope

Use this note when:
- the project is `KR Coupang INC14 7F`
- `11区` area pause / emergency stop can trigger but cannot be released normally
- the workaround is `system pause -> release`
- the user needs a closed example connecting RMS logs, Venus config, and field door status

## 1. Issue Summary

Customer provided two incidents on `2026-05-10`:
- `10:21` trigger area 11 stop, release failed, later recovered by `system pause -> release`
- `14:09` trigger area 11 stop again, release failed again, later recovered by `system pause -> release`

Field feedback also said:
- after safety door trigger, passing the safety door again does not itself restore the stop state

Earlier similar field history existed on `2025-12-12` in `12区` and `14区`:
- pause became active after key operation
- the door could not be opened normally

## 2. Key Log Conclusion

The trigger path was normal.

Confirmed trigger evidence:
- `2026-05-10 10:21:34` RMS received `ROBOT#NEXTSTOPAREA#NEXT[1]STOP[1]AREA[11]`, `taskId=113575`, `deviceInfoId=995`
- `2026-05-10 14:09:49` RMS received the same area-11 trigger, `taskId=113637`, `deviceInfoId=995`

RMS then completed the area-stop callback:
- area 11 robots were judged stopped
- RMS sent `DEVICE#ROBOTSTOP[1]AREA[11]` back to DMP

This proves:
- `deviceInfoId=995` is the correct trigger-side device for area 11
- the issue is not "wrong trigger device"

Important interpretation correction:
- RMS area object logs also showed `extProperties.deviceId=989`
- that value is not the real trigger-side equipment id
- the real trigger-side device for this case is the DMP callback `deviceInfoId=995`

## 3. Break Point

The break point was in the reset chain, not the trigger chain.

Observed pattern:
- trigger callback existed
- stop callback existed
- normal release path did not complete
- field needed `system pause -> release`

From the incident analysis path used in this case, the decisive checks were not only in RMS logs:
- Venus task/device correlation
- Venus `device_info` configuration details
- handover/config-file consistency
- recovery controller and door mapping
- field door-state verification

## 4. Venus-side Configuration Findings

Reusable finding path from this case:

1. From RMS logs, first identify the trigger task and trigger device.
   - in this case, `taskId=113575`, `deviceInfoId=995`

2. In Venus `http://172.26.34.52/static/venus`, use the same task / time / device to verify the same equipment event.

3. In Venus `device_info`, open `details`.

4. Inspect:
   - `trigger-task`
   - `translation`

5. The critical finding in this case:
   - the device side did not have a proper reset `RESET` path configured

This explains why:
- area 11 could be triggered normally
- but normal area release could not be completed from the configured path

## 5. Deployment / Handover Check

The implementation handover configuration also did not match the expected reset configuration.

Support action rule from this case:
- if Venus actual config and handover config do not match, escalate to implementation
- do not continue treating it as a pure RMS runtime bug

## 6. Recovery Controller And Door Scope

In Venus:
- search `device_type_name = 恢复控制器`
- search `device_id = area11`

Result used in this case:
- area 11 recovery controller manages three safety doors

This matters because:
- one door not fully closed can block the whole area reset
- field may think "the operated door is closed", while another linked door still prevents release

## 7. Field Door-State Verification

Door state was checked in:
- `http://172.26.34.52/venus/tools/command.html`

Interpretation used in this project:
- `0` means the door is not closed
- `1` means the door is closed

Additional RMS-side confirmation:
- in `地图监控 -> 设备管理`, the safety door showed an exclamation mark
- that indicates the door was still not in a fully closed / normal state from RMS's perspective

## 8. Root Cause

The visible symptom was:
- area 11 stop could trigger
- release repeatedly failed
- only `system pause -> release` could recover

The confirmed root-cause chain for support handling was:
- area 11 trigger device `995` was correct
- the reset side was not configured / aligned correctly in Venus `device_info` and implementation handover
- area 11 recovery controller covered three doors, so door-state completeness mattered
- field-side recovery was not satisfied by closing the door alone; the reset button action was also required

## 9. Temporary Recovery

Safe recovery used in practice:
- verify all linked doors under area 11 are actually closed
- confirm the recovery/reset button is pressed
- if still needed, use `system pause -> release` as a temporary workaround

## 10. Long-Term Fix

- complete and correct the Venus `device_info` reset configuration
- align actual deployment with the handover/config file
- verify area11 recovery controller to door mapping during implementation review
- train field that door closing alone does not equal reset completion

## 11. Future Recognition Rule

If an area stop can trigger normally and RMS can complete `DEVICE#ROBOTSTOP`, but release keeps failing until `system pause -> release`, first check:
- Venus `trigger-task` / `translation`
- whether `RESET` is configured
- handover/config consistency
- recovery controller coverage
- all related door states
- whether field also pressed the reset button

Do not first classify it as "RMS used the wrong trigger device" unless the DMP callback `deviceInfoId` itself is proven wrong.
