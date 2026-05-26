# Case: Unilever 1090 PATH_NOT_CONNECTED After Rotation

Case type:
- project-specific field-confirmed RCA
- keep both log-based chain reconstruction and final field-confirmed root cause

Project and scope:
- project: Unilever
- robot: `5341090` (site alias `1090`)
- key window: `2026-04-13 15:40:50` to `15:41:03`
- core files:
  - `athena-2026-04-13-15-02.log` for incident start
  - `athena-2026-04-13-15-03.log` for later persistence evidence

## What happened

At around `15:40:50`, RMS sent three command packets to robot `1090`. The second and third looked identical in client view.

Log reconstruction:
1. `15:40:50.736`
   - send for `taskId=45755542`, `jobId=164978657`
   - task type is temporary `GO_SOMEWHERE_TO_STAY`
2. shortly after, this temporary task was cancelled due to RS head-on context
3. `15:40:50.906`
   - send for new temporary task `taskId=45755543`, `jobId=164978659`
4. `15:40:53.908`
   - same `taskId=45755543` re-sent after handshake timeout
5. later, actual business task `taskId=45755552`, `jobId=164977780` entered planning
6. planning repeatedly failed with `failedReason:PATH_NOT_CONNECTED`

Important distinction:
- the three sends were not three copies of the same business task
- they were temporary move-stay commands plus resend behavior before the real business task plan attempt

## Earlier log-only inference

Log-only inference can reliably conclude:
- command sending happened
- the business task planning input was:
  - start: cell `14930849`
  - dest: cell `10661007`
  - result: repeated `PATH_NOT_CONNECTED`

This supports "planner cannot find a connected route for the business task," but does not by itself prove the exact physical cause.

## Field-confirmed final root cause

Final field conclusion (authoritative):
- around `2026-04-13 15:40:58`, robot rotated
- rotation/posture mismatch made the route unreachable
- therefore repeated `PATH_NOT_CONNECTED` was driven by robot pose drift, not by duplicate task creation

Final RCA wording:
- visible symptom: repeated send records and later no-path planning
- actual break point: business task planning after pose change
- final root cause: robot rotation around `15:40:58` caused reachability failure

## Reusable support rule

When facing "multiple sends + later PATH_NOT_CONNECTED":
1. split command timeline from planning timeline first
2. confirm whether repeated sends are resend of the same temporary task
3. anchor on the first `PATH_NOT_CONNECTED` line for the actual business task
4. if replay/site confirms posture drift or rotation, use that as final root cause
5. keep earlier command-resend interpretation as context, not final cause

## Notes for future writeups

Always preserve two layers in the case record:
- layer A: evidence-based log reconstruction
- layer B: field-confirmed final root cause

If A and B differ in precision, keep both and clearly mark B as final.
