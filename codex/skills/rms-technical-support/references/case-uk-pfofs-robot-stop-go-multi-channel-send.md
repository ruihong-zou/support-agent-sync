# UK PfoFS Robot Stop-Go Caused by Multi-Channel Sends

## Scope

Use this case note for RMS incidents where an RS robot moves intermittently, stops often, then recovers after a robot restart. The confirmed project case was `UK_PfoFS` / Bedford, ticket `P260513-0006`, robot `5321095`, warehouse job `207743604`, local abnormal window `2026-05-13 06:58-07:02`.

## Symptom

Customer video reported the robot "moves for a while, stops, then slowly moves a little again". The originally reported time `07:18-07:22` did not match RMS execution logs; the actual matching execution window was `06:58-07:02`.

RMS snapshots during the true window showed:

- robot remained online and `robotState=NORMAL`
- no emergency stop evidence: `stopState=NORMAL`
- no resource wait evidence: `waitRobotIds=[]`, `waitForCells=[]`
- path planning succeeded and the robot eventually reached the fetch point
- repeated `movingMode=STOP`
- task instruction handshake timeout and repeated dispatch `WAIT`
- `receivedCommCount` / `receivedDispatchCount` lagged behind the current send counters

## Evidence Pattern

Important evidence boundary:

- Athena/RMS business logs can prove the symptom chain: handshake timeout, `receivedCommCount` lag, repeated `WAIT`, `receivedDispatchCount` lag, and `movingMode=STOP`.
- They usually cannot prove the multi-channel repeated-send root cause by themselves.
- To verify this root cause, request the corresponding `server` logs for the exact abnormal window and analyze them with ROBODM together with robot `control` logs.
- The expected server/control evidence is that RMS sent too many frames to the same robot in the abnormal period, for example multiple frames within about 1 second instead of the normal about 3-second cadence.

Task instruction handshake:

- RMS sent `GO_FETCHING_BOX` around `06:57:53`.
- Robot kept reporting the old received instruction `GO_SOMEWHERE`.
- `timeout to send instruction, try to re-send` repeated.
- The robot confirmed `GO_FETCHING_BOX` around `06:58:13`, about 20 seconds later.

Dispatch consumption:

- During movement, RMS repeatedly sent `WAIT` dispatch instructions.
- `dispatchCount` was often one ahead of `receivedDispatchCount`, for example `104994/104993`, `104995/104994`, `104999/104998`.
- While lagging, robot snapshots often showed `movingMode=STOP`; after consuming the dispatch it moved to the next short segment and then repeated the pattern.

Next task handshake:

- After fetch-point arrival, RMS sent `GO_RETURN_BOX` around `07:02:39`.
- Robot still reported `rcvdInstr=GO_FETCHING_BOX`.
- `GO_RETURN_BOX` was confirmed only around `07:03:05`, about 26 seconds later.

## Confirmed Root Cause

Development-side analysis concluded that the robot likely had an earlier abnormal condition and connected to RMS through different channels. RMS retained or recorded multiple channels for the same robot, then sent frames to each channel. As a result, the robot received too many frames in the same period.

The normal cadence should be about one frame every 3 seconds. In the abnormal period, hardware L2 observed roughly multiple frames within about 1 second. ROBODM analysis of the corresponding `server` logs and robot `control` logs can prove the excessive sends.

The excessive multi-channel sends caused robot-side instruction interaction and acknowledgement to slow down. RMS then observed task handshake timeout, dispatch acknowledgement lag, repeated `WAIT`, and intermittent `STOP`.

## What This Is Not

Do not conclude the stop-go symptom is caused by emergency stop, path planning failure, wait cells, or robot-to-robot blocking when the logs show:

- `stopState=NORMAL`
- `waitRobotIds=[]`
- `waitForCells=[]`
- no `PATH_NOT_CONNECTED` or first-plan failure
- the robot eventually follows the planned path and reaches the endpoint

Also avoid using unrelated later robot-side errors as the root cause if their timestamps do not match the video window. In this case, a later "path point count exceeded" message around `07:06` did not match the `06:58-07:02` symptom window, so it was not treated as the root cause.

## Recovery

Temporary recovery:

- Restart the robot. In this case, restart cleared the abnormal channel/connection state and the robot recovered.

Long-term fix:

- Upgrade the project to RMS `5.7` if possible.
- Do not assume RMS `5.9` is suitable for old robots; in this case the robot was too old for a direct `5.9` upgrade.

## Recognition Rule

When an old RS robot intermittently stops while RMS shows successful planning, repeated task handshake timeout, `receivedDispatchCount` lag, repeated `WAIT`, and no wait cells or emergency stop, ask hardware/development to check whether the same robot has multiple active or retained RMS channels. Request ROBODM analysis of the corresponding `server` logs and robot `control` logs to verify whether RMS sent too many frames to the robot.

Do not close this root cause using only Athena business logs. If `server` logs for the incident window are missing, state that Athena logs prove the symptom but not the multi-channel repeated-send cause, then request the smallest server-log window covering the abnormal time plus a few minutes before reconnect/restart events.
