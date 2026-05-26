# Case Note: AU_Test robot 1192340 queue deadlock

Source label:
- project/context: `AU_Test`
- log file: `D:\LOGS\RMS_SUPPORT\ISSUES\AU_Test_问题1\01_logs\athena (4).log`
- issue symptom: robot `1192340` not moving
- final field conclusion provided by user: `1192329` robot position offset caused a deadlock with the robot ahead

## Final Judgment

The visible symptom was `robot 1192340 not moving`, but the actual break point was a queue deadlock near station `3`.

Final field conclusion:
- robot `1192329` had position deviation
- due to the deviation, it deadlocked with the robot in front
- `1192340` became a downstream waiting symptom inside the same queue chain

This should be treated as a project-specific confirmed conclusion, stronger than the earlier log-only hypothesis.

## Log Pattern

Useful recognition pattern from this case:
- affected robots stay in `QUEUING` / `QUEUE_NEXT`
- `movingMode=STOP`
- `allocatedStatus=OCCUPIED`
- `waitRobotIds` point to another queue robot
- the paired robot also shows `allocatedStatus=OCCUPIED` and waits back into the same cell chain
- station queue membership remains nearly unchanged for multiple scheduler snapshots

Example evidence from the log:
- robot `1192340` waited on robot `1192329`
- robot `1192329` waited on robot `1192340`
- station `3` queue membership stayed fixed across repeated snapshots

## Support Interpretation

When this pattern appears, do not stop at "robot not moving".

First interpretation:
- this is likely a queue-resource waiting symptom
- check whether one robot in the chain has position drift or localization offset
- if the position drift is real, the deadlock is not purely a scheduling logic issue

## Temporary Recovery

Field recovery in this case:
- move the blocked robot out to the highway
- reboot the robot
- queue execution can then recover

Use this only as immediate recovery. It does not remove the underlying position deviation risk.

## Long-Term Follow-Up

Project/customer note from the user:
- customer side did not pursue this case further
- the current plan is to go onsite for calibration only if this starts happening frequently

Recommended support note:
- if similar queue deadlocks recur on the same robot or same station queue, prioritize robot calibration / localization verification
- treat repeated mutual waits plus manual recovery as a sign that physical position accuracy may be part of the root cause

## Reuse Rule

Reuse this case when:
- the symptom is "robot assigned but not moving" or "queue blockage"
- logs show mutual waiting in queue cells
- field feedback mentions position offset, localization drift, or recovery after manual dragging/restart

Do not generalize this case to every queue deadlock. Confirm whether the deadlock is caused by:
- pure queue occupancy logic
- stale resource state
- or robot position deviation like this case


