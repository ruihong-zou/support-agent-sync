# WMS Scope Boundary

Use this note to separate WMS business issues from RMS execution issues.

## WMS Owns

- order, ASN, receipt, shipment, wave, and inventory document lifecycle
- business validation and document creation
- allocation, release, and strategy decisions
- inventory status and business state convergence
- interface receive, send, callback, and message persistence
- master data and rule configuration
- station business convergence after RMS arrival, such as picking detail completion, `deliver-back`, station memory cleanup, and leave-station trigger generation

## RMS Owns

- robot task generation after execution intent reaches RMS
- robot dispatch, path planning, queue, charger, elevator, and map resources
- robot execution callbacks and movement-level exception handling
- movement after WMS has already produced the correct downstream intent

## Typical Boundary Examples

- WMS did not create or release the business document:
Owner is WMS or upstream.

- WMS created the document, but release conditions were blocked by inventory rule or master data:
Owner is WMS.

- WMS already produced the correct execution intent and downstream payload, but RMS did not dispatch or execute movement:
Owner is RMS.

- RMS already delivered the box or shelf to the station, but the robot keeps waiting because WMS did not finish station business convergence or did not send the next leave / return intent:
Owner is WMS.

- WMS status is wrong only because RMS execution callback never returned:
Boundary case. Check first whether callback was sent, received, and persisted. Final owner depends on the first missing step.

- WMS status is wrong because RMS callback did return, but WMS callback handling, memory cleanup, detail convergence, or duplicate-consume logic did not close the state:
Owner is WMS.

- Upstream order payload itself is wrong or missing required fields:
Owner is upstream system, not WMS.

## Common Misleading Symptoms

- "Robot does not leave workstation" looks like RMS, but if RMS already shows `ARRIVED` and WMS has unfinished station detail, the root cause is usually WMS.
- "WMS still shows unfinished task" looks like WMS, but if WMS already sent correct execute / return / cancel intent and RMS never advanced or never called back, the root cause is RMS.
- "Both sides show something" is not enough. Find the first missing next step.

## Cross-System Decision Rule

Use this three-step rule:

1. Find the last correct state.
2. Find the exact WMS-RMS handoff event.
3. Find the first missing or abnormal next step.

Whichever side owns that first missing step owns the root cause.

## Handoff Rule

When handing off, summarize the evidence as:

1. last correct WMS business state
2. exact downstream call or event sent from WMS
3. first missing or abnormal downstream evidence
4. why the remaining problem is no longer a WMS business-chain issue

If the case is being handed from RMS back to WMS, summarize the evidence as:

1. last correct RMS movement or callback state
2. exact arrival / callback / completion evidence seen in RMS
3. first missing WMS business convergence step
4. why the remaining problem is no longer an RMS movement issue
