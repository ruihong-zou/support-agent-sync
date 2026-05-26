# CN Starbucks 48940478 PP Return Blocked By Missing Upstream Shelf Call

## Scope

Project: `CN_杭州星巴克`

Issue: `48940478` DELIVER_BOX task stayed unfinished for a long time.

Central objects:
- Box task: `48940478`
- Box: `D0000F079000000010087`
- PP station / park: `stationId=6`, `parkId=601`
- Return stage: `56877230`
- PP return device job: `43716814`
- Later shelf call: `HJ00147` to `parkId=601`
- Shelf call request: `48944001`
- Robot shelf job: `48944003`
- Robot: `1231468`

## Final Conclusion

This was an upstream business-flow issue, not an RMS robot dispatch issue.

The upstream system first sent a box `GO_FETCH` and later sent the box `GO_RETURN`, but did not send a shelf/container call to `parkId=601` until about one hour later. During that gap, the PP return device job stayed assigned and repeatedly reported that no park shelf was available:

`parkShelf not on park, parkShelfInfo:null`

When the upstream finally sent `DELIVER_CONTAINER / GO_FETCH` for `HJ00147` to `parkId=601`, RMS brought that shelf to the PP station. The waiting box return job then tried to select a return lattice on the current park shelf and failed because `HJ00147` side `BACK` was full:

`failed to selectLattice, for shelf [HJ00147] side [BACK] is full`

The root cause chain is:

`upstream sent box GO_RETURN -> no upstream shelf call to 601 for about one hour -> PP return job waited with parkShelfInfo:null -> upstream later called HJ00147 to 601 -> RMS brought HJ00147 -> PP selected current park shelf for return -> HJ00147 BACK was full -> SHELF_SIDE_OVERFLOW -> task remained GO_RETURN EXECUTING until DELETE`

## Evidence Timeline

| Time | Conclusion | Details | File reference |
|---|---|---|---|
| `2026-05-19 08:04:58.995` | Upstream sent box fetch request | RMS received `RobotTaskRequestMsg` from `/23.158.138.5:59808`, `GO_FETCH`, box `D0000F079000000010087`, `parkIds=["601"]`, requestId `2ac80fb8-a2a1-4169-9b4c-3fde25dc8651`. | `athena-2026-05-19-08-1.log.gz:161984` |
| `2026-05-19 08:04:58.999` | RMS created box task | RMS created `48940478` and stage `56877170` for `GO_FETCH`. | `athena-2026-05-19-08-1.log.gz:162013`, `athena-2026-05-19-08-1.log.gz:162014` |
| `2026-05-19 08:05:11.448` | Box fetch completed | PP callback showed the box reached `PP60102`; the box-fetch-to-station path was normal. | `athena-2026-05-19-08-1.log.gz:168662` |
| `2026-05-19 08:05:43.404` | Upstream sent box return request | RMS received `RobotTaskUpdateRequestMsg`, `instruction=GO_RETURN`, task `48940478`, processCode `10002003`. | `athena-2026-05-19-08-1.log.gz:187231` |
| `2026-05-19 08:05:43.457` | PP return job created | Device job `43716814` was created for return from `PP60102`, but it had no current task yet. | `athena-2026-05-19-08-1.log.gz:187273` |
| `2026-05-19 08:13:35.291` | Return job waited for shelf | `43716814` stayed `ASSIGNED`, `currentTaskId=null`, `startTime=null`, with `parkShelf not on park, parkShelfInfo:null`. | `athena-2026-05-19-08-2.log.gz:17621` |
| `2026-05-19 09:01:35.306` | Still no park shelf | The same PP return job still had `parkShelfInfo:null`, proving the long wait was before a usable shelf arrived at `601`. | `athena-2026-05-19-09-1.log.gz:51726` |
| `2026-05-19 09:05:21.522` | Upstream finally called shelf | RMS received `DELIVER_CONTAINER / GO_FETCH`, `shelfCode=HJ00147`, `parkIds=["601"]`, `neededSides=["B"]`, `stationId=6`, requestId `c841fa2a-3000-4d7e-8e88-48dd53a96a7b`. | `athena-2026-05-19-09-1.log.gz:170657` |
| `2026-05-19 09:05:21.591` | RMS pushed shelf task | RMS built `callShelfDirectly` shelf task `48944003` for `HJ00147` to `parkId=601`. | `athena-2026-05-19-09-1.log.gz:170776`, `athena-2026-05-19-09-1.log.gz:170779` |
| `2026-05-19 09:06:15.984` | Return lattice selection failed | PP/DTS tried the waiting return job against current shelf `HJ00147` and failed because side `BACK` was full. | `athena-2026-05-19-09-1.log.gz:202303` |
| `2026-05-19 09:06:16.541` | RMS received return failure | Box task `48940478` received `boxError`, failure `SHELF_SIDE_OVERFLOW`, code `31007`, shelf `HJ00147`, side `BACK`. | `athena-2026-05-19-09-1.log.gz:202633` |
| `2026-05-19 09:42:22.242` | Task was externally deleted | RMS received `DELETE` for task `48940478` from `/192.168.10.188:64338`, user `admin`. | `athena-2026-05-19-09-4.log.gz:13922` |
| `2026-05-19 09:42:22.246` | RMS canceled task | `48940478` became `CANCELED` and was removed from the warehouse job pool. | `athena-2026-05-19-09-4.log.gz:13938`, `athena-2026-05-19-09-4.log.gz:13939` |

## Core Lines

| Time | Conclusion | Details | File reference |
|---|---|---|---|
| `2026-05-19 08:05:43.404` | Box return was requested | Upstream sent `GO_RETURN` for `48940478`, but no shelf call for `601` was present yet. | `athena-2026-05-19-08-1.log.gz:187231` |
| `2026-05-19 08:13:35.291` | Return waited for shelf | PP return job `43716814` had `parkShelfInfo:null`, so it could not select a return lattice. | `athena-2026-05-19-08-2.log.gz:17621` |
| `2026-05-19 09:05:21.522` | Upstream called HJ00147 late | The first matching `DELIVER_CONTAINER` request to `parkId=601` in the investigated window arrived about one hour later. | `athena-2026-05-19-09-1.log.gz:170657` |
| `2026-05-19 09:06:15.984` | Full shelf side caused final failure | `HJ00147 BACK` had no return lattice, producing `SHELF_SIDE_OVERFLOW`. | `athena-2026-05-19-09-1.log.gz:202303` |

## Recognition Pattern

Use this case when:
- A PP box `GO_RETURN` task is stuck after the box already reached a PP lattice such as `PP60102`.
- The return device job has `stageType=RETURN`, `jobStatus=ASSIGNED`, `currentTaskId=null`, `startTime=null`.
- Repeated `DTS-JOB-trace` or compose logs contain `parkShelf not on park, parkShelfInfo:null`.
- No matching upstream `DELIVER_CONTAINER / GO_FETCH / parkIds=[<same park>]` request appears until much later.
- After a shelf finally arrives, the return fails with `SHELF_SIDE_OVERFLOW` or similar lattice-selection failure.

## Investigation Rule

When diagnosing PP return waiting:

1. Separate box tasks from shelf/container tasks. A `DELIVER_BOX GO_RETURN` request does not prove that a shelf has been called to the PP station.
2. Search the exact park/station for upstream shelf calls:
   - `DELIVER_CONTAINER`
   - `GO_FETCH`
   - `parkIds:["<parkId>"]`
   - `stationId=<stationId>`
   - `shelfCode`
3. If the box return job repeatedly shows `parkShelfInfo:null` and no shelf call exists in that window, classify the delay as upstream not providing a shelf to the station, not RMS dispatch delay.
4. If a shelf arrives later and return fails with `SHELF_SIDE_OVERFLOW`, separate the two break points:
   - waiting delay: missing/late upstream shelf call
   - final return failure: current shelf side full during PP/DTS lattice selection

## Recovery And Fix

Temporary recovery:
- Have upstream or operations provide a valid return shelf to the affected PP station with available lattice capacity.
- If a shelf has already arrived but is full on the needed side, free a lattice, call a different valid shelf, or handle the box as a PP exception.
- Clear or cancel the stuck box return task only after confirming the physical box location and business ownership.

Long-term fix:
- Upstream should couple box return with timely shelf/container calls for the same PP station.
- Upstream should avoid calling a shelf side that has no available return lattice, or receive/act on RMS full-side feedback.
- RMS/PP exception handling should make `parkShelfInfo:null` waits and `SHELF_SIDE_OVERFLOW` failures visible as actionable business exceptions instead of leaving the main task in `GO_RETURN EXECUTING` indefinitely.
