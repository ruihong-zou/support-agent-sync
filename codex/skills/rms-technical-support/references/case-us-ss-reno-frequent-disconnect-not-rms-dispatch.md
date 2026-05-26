# US SS RENO: Frequent disconnect is not first broken at RMS dispatch

## Scope

Use this note when:
- the project is `US_SS_RENO`
- the symptom is frequent reconnect and disconnect
- hardware analysis says the control table shows task instructions but seems to lack dispatch instructions
- the user wants to know whether RMS scheduling or dispatch is really the root cause

## Central Example

- Robot: `1355416`
- Local time window: `2026-04-09 05:35` to `06:15`
- Field symptom: robot frequently offline
- Hardware-side suspicion: RMS dispatch problem because control-side records looked like task instructions without stable dispatch instructions

## What the logs actually show

### 1. Repeated communication cycle

The dominant pattern is:

`bindChannel -> CONNECTED_AGAIN -> NORMAL -> DISCONNECTED -> removeRobotChannel / IdleChannelInboundHandler`

This repeats roughly every minute and sometimes faster.

Typical evidence:
- `bindChannel`
- `robot set robotState from DISCONNECTED to CONNECTED_AGAIN`
- `robot set robotState from NORMAL to DISCONNECTED`
- `IdleChannelInboundHandler` closes the channel
- `removeRobotChannel`

## 2. Most disconnect windows happen with no active task

In many reconnect snapshots, the robot has:
- `jobIds=[]`
- `taskIds=[]`
- `currJob=null`
- `currTask=null`
- `dispatchInstr=WAIT`

This means the robot is already unstable even when RMS is not actively trying to run a live task on it.

Interpretation:
- "no stable dispatch instruction" is not enough to prove RMS dispatch failure
- the robot may simply be disconnecting before any stable control chain can continue

## 3. RMS still can dispatch later

If a later window shows RMS successfully assigning a new task body to the same robot, that is important counter-evidence against "RMS cannot dispatch".

In the example case:
- RMS later assigned `jobId=55798213`
- `taskId=31706242`
- `taskType=DELIVER_SHELF`
- `taskAction=GO_FETCH`

This proves RMS dispatch capability still exists in the same incident timeline.

## 4. Multi-robot drop window matters

When several robots show `removeRobotChannel` in the same second-level window, prioritize network or communication-layer investigation over robot-specific scheduling logic.

This is especially strong when many different robot IPs or IDs drop around the same timestamp.

Interpretation:
- likely communication or network-layer instability
- not a single robot's isolated RMS dispatch bug

## Support conclusion

Recommended wording:

`The visible symptom is that hardware-side control records appear to lack stable dispatch instructions, but the actual break point is earlier: the robot channel repeatedly reconnects and then disconnects again. In this case RMS dispatch is not the first broken link. The communication channel is unstable, and later logs still prove RMS can assign a new task to the same robot.`

## What to check next time

1. Confirm whether the robot had an active `currJob` / `currTask` during the disconnect window.
2. Search for `bindChannel`, `CONNECTED_AGAIN`, `DISCONNECTED`, `IdleChannelInboundHandler`, and `removeRobotChannel`.
3. Check whether the channel is being closed after idle timeout.
4. Check whether multiple robots drop channels in the same second or minute window.
5. Check whether RMS later assigns a new task to the same robot.

## Recovery vs Root Cause

- Temporary recovery:
  - stabilize network or robot communication first
  - align robot hardware logs with RMS channel close timestamps

- Root cause direction:
  - communication instability or socket-level idle disconnect
  - not RMS dispatch generation as the first break point
