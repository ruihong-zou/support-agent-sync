# RMS-WMS Boundary And Handoff

Use this note when the symptom appears in one system, but the first proven break point may actually belong to the other system.

## Core Rule

Do not assign ownership from the visible symptom alone.

Always decide ownership from:

1. the last correct state
2. the exact downstream handoff
3. the first missing or abnormal next step

## Common Misleading Patterns

### Looks Like RMS, But Root Cause Is WMS

- Robot reaches station and stays at `BOX_ARRIVED` / `STAYING_STATION`.
- Replay looks like "robot did not leave".
- RMS has already delivered the box or shelf correctly.
- The expected next RMS movement never starts because WMS did not close the business detail, did not finish `deliver-back`, or did not send the next leave / return intent.

Typical evidence:

- RMS shows arrived callback already happened.
- WMS has one residual business detail or station memory residue.
- WMS logs show `invalidPutQuantity`, unfinished picking detail, callback cleanup gap, or no next business trigger after arrival.

Ownership:

- WMS if the first proven missing step is business convergence after arrival.

### Looks Like WMS, But Root Cause Is RMS

- WMS page or memory shows task unfinished, shelf not returned, box not left, or status not converged.
- Operators report "WMS still shows task running".
- But WMS had already sent correct execution intent or cancel / return / dispatch request.
- The first missing step is RMS job generation, path planning, dispatch, callback, or final callback persistence.

Typical evidence:

- WMS request or callback-send logs are complete.
- RMS lacks the expected job, stage, dispatch, or callback.
- Or RMS rejected execution because of queue, map, elevator, charger, endpoint, or robot eligibility.

Ownership:

- RMS if the first proven missing step is after the WMS-to-RMS handoff.

### Shared Boundary Case

- WMS says it sent the intent.
- RMS says it sent or received a callback.
- Final states still do not converge.

Typical causes:

- callback race
- duplicate consume
- out-of-order status handling
- one side persisted state, the other side ignored or overwrote it

Ownership:

- Shared until the first missing persistence or cleanup step is identified.

## RMS Investigation Shortcut

When a case starts as an RMS symptom, use this shortcut:

1. Confirm whether RMS really failed before arrival.
2. If RMS already shows normal `GO_FETCHING -> GO_DELIVERING -> ARRIVED`, stop assuming the root cause is movement.
3. Ask what WMS was expected to do next:
   - create station operation
   - complete picking or putaway detail
   - send `GO_RETURN` / leave-station intent
   - converge callback state
4. If that WMS step is missing, hand the case to WMS with exact arrived evidence.

## WMS Investigation Shortcut

When a case starts as a WMS symptom, use this shortcut:

1. Confirm whether WMS created or sent the correct execution intent.
2. If WMS already sent it, stop assuming the root cause is document logic.
3. Ask what RMS was expected to do next:
   - create warehouse job / robot job
   - allocate resource
   - plan path
   - dispatch instruction
   - send callback
4. If that RMS step is missing, hand the case to RMS with the exact handoff evidence.

## Handoff Output Template

When handing off between WMS and RMS, summarize the boundary in four lines:

1. `Last correct state`
2. `Exact handoff`
3. `First missing or abnormal next step`
4. `Ownership decision`

## Recognition Rules

Suspect WMS ownership when:

- RMS movement already completed the visible transport goal
- the robot is waiting at station or arrived state
- WMS still has detail-level business work to close
- RMS has no evidence of a next movement request

Suspect RMS ownership when:

- WMS already created or sent the correct execution request
- the next missing evidence is RMS job, task, route, dispatch, or callback
- WMS state is stale only because RMS execution never advanced or never called back
