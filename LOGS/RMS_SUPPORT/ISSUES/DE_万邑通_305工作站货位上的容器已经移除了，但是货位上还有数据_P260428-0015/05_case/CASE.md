# RMS Preliminary Analysis

> Status: Not root-cause confirmed yet. This note only records current evidence, working hypothesis, and pending confirmation items.

## 1. Issue Summary

- What happened:
  `LX077520` had already been removed from RMS container data, but station `305` still showed residual box occupancy on the map and RMS continued to treat it as a valid box-lattice relation.
- Time range:
  `2026-04-28 06:43:33` to `2026-04-28 07:04:26` (log evidence window)
- Affected object/resource:
  Box `LX077520`, station `305`, residual lattice relation `LATTICE:01900321`
- Site/project:
  `DE_wanyitong`

## 2. Expected Flow

- Normal RMS chain:
  Winit outbound request -> RMS checks whether the box already has active task/state -> if box already removed, no further fetch/return job should be created -> map occupancy should be cleared.
- Expected next step after the last normal event:
  After `removeBox`, RMS should stop deriving any new `GO_FETCH/GO_RETURN` chain from the old lattice relation, and the map should no longer show the box on the station-side lattice.

## 3. Findings

- Logs:
  At `06:43:33.811`, Winit pushed outbound task for `LX077520` from `01900321` to `LS05`.
  At `06:43:33.819`, RMS queried current task info for `LX077520` and got `Query data not found`, which means the box task side was already empty.
  At `06:43:33.821`, RMS still created outbound stage `31655256` for `LX077520`, with `startContainerLocation=LATTICE:01900321` and `containerStatusChange=REMOVE_BOX`.
  At `06:43:33.995` to `06:43:34.004`, the same stage was immediately converted into WTS/RTS `GO_FETCH` / `GO_RETURN` chain, proving the lattice relation was still usable by scheduling.
  At `06:43:38.328` to `06:43:38.330`, RTS still saw `Lattice:01900321` as `status:OCCUPIED` and `relateBox:LX077520`.
  At `07:04:26.154`, RMS was still printing allocation failure for `boxCode:LX077520 stationId:305`, showing the stale relation kept participating in downstream scheduling.
- DB:
  Based on the user-provided SQL screenshot, querying `box_code = 'LX077520'` returned no record, which is consistent with "container data already removed".
- Runtime resource/map/config:
  The runtime contradiction is: box master/task-side data is gone, but map-side lattice occupancy for `01900321` still points to `LX077520`.
- Code:
  No code defect evidence is needed for this case. The evidence already closes at runtime state residue.

## 4. Break Point

- Exact step where the chain stopped or diverged:
  The divergence appears to happen after box removal: RMS no longer had active task data for `LX077520`, but the map/lattice relation may not have been cleared, so WTS still reconstructed business flow from `startContainerLocation=LATTICE:01900321`.

## 5. Working Hypothesis

- Current hypothesis:
  Historical residue in the box-to-lattice relation. The box record was removed, but lattice `01900321` may still have retained occupancy/binding to `LX077520`, so later 305 outbound logic kept treating it as a fetchable box.
- Visible symptom:
  Station `305` showed a stuck box on the map even though RMS container data had already been removed.
- Confidence note:
  This is only the current best-fit explanation from the available logs and screenshots. It is not yet a final confirmed root cause.

## 6. Temporary Recovery

- Safe recovery action:
  If on-site confirmation agrees that the problem is stale lattice occupancy, clear the residual lattice status for the actual occupied lattice code shown on the map.
  For this case, current log evidence points to `01900321` as the most likely stale relation to clear.
  If the live UI currently shows another stale lattice code instead, use that visible lattice code in the same script.

  Suggested script:

  ```java
  import java.util.Objects;
  import com.geekplus.athena.engine.resource.WarehouseHolder;
  import com.geekplus.metis.base.common.spring.util.ApplicationContextUtil;
  import com.geekplus.athena.engine.resource.map.box.component.LatticeComponent;
  import com.geekplus.athena.engine.resource.map.box.Lattice;

  LatticeComponent latticeComponent = ApplicationContextUtil.getBean(LatticeComponent.class);

  if (Objects.nonNull(latticeComponent)) {
      Lattice lattice = latticeComponent.get(WarehouseHolder.getWarehouse(), "01900321");
      if (Objects.nonNull(lattice)) {
          latticeComponent.clearLatticeStatus(WarehouseHolder.getWarehouse(), "01900321");
      }
  }
  ```

## 7. Long-Term Fix

- Code/config/process improvement:
  Add a post-check in the remove-box handling path so that when box master data is removed, any residual lattice relation is also reconciled or alarmed.
  Add an operational verification step for 305 outbound exceptions: when DB says box is gone but map still shows occupancy, directly compare `box table` and `lattice relateBox/currentLattice` state before reissuing business tasks.

## 8. Verification

- End-to-end checks after recovery:
  Confirm the map no longer shows `LX077520` on station `305`.
  Recheck DB/UI to confirm `LX077520` is absent from box data and absent from lattice occupancy.
  Confirm no new WTS/RTS scheduling lines continue to appear for `LX077520` after cleanup.
  If needed, verify that station `305` no longer reports box-capacity contention caused by `LX077520`.

## 9. Pending Confirmation

- Confirm whether the on-site residual lattice code is indeed `01900321`.
- Confirm whether there is a direct remove-success / relation-clear gap for `LX077520`, or whether another intermediate business step rewrote the box location after remove.
- Confirm whether the intended external recovery should use script cleanup only, or whether the site also expects DB / map-state cross-check before execution.
