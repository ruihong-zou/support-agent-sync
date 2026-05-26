# Case: KR Coupang INC28 Cell Code and QR Code Mismatch

Case type:
- project-specific map data consistency case
- single-point `node_code` and `qr_code` mismatch

Project:
- `KR Coupang INC28`

## 1. Issue Summary

Only one map node had inconsistent coding:
- `node_code` and posted QR code did not match
- no valid `cell code` exists for `19351025`
- robots could still move through that location
- customer requested data consistency correction even though on-site flow was not currently blocked

This indicates a likely implementation labeling mistake (wrong QR sticker at deployment), not a systemic routing failure.

## 2. Field Conclusion

Field assessment:
- likely wrong QR code pasted during implementation
- currently no broader spread: other `cell code` and `qr code` pairs are consistent
- this is a unique mismatch point

## 3. Applied SQL Strategy

Safe approach used:

```sql
CREATE TABLE athena.t_chaos_map_node_20260413 LIKE athena.t_chaos_map_node;

INSERT INTO athena.t_chaos_map_node_20260413
SELECT * FROM athena.t_chaos_map_node;

UPDATE athena.t_chaos_map_node
SET qr_code = '19251125'
WHERE node_code = '19251125';
```

Meaning:
- full backup snapshot first
- single-row correction second
- avoid broad updates

## 4. Why This Fix Is Preferred

- minimal blast radius
- reversible
- aligns map data to actual intended cell identity
- satisfies customer requirement for consistency

## 5. Mandatory Verification After Update

Run at least:

```sql
SELECT node_code, qr_code
FROM athena.t_chaos_map_node
WHERE node_code = '19251125';

SELECT COUNT(*)
FROM athena.t_chaos_map_node
WHERE qr_code = '19351025';
```

Expected:
- `node_code` and `qr_code` both equal `19251125`
- no residual `19351025` record

Then do one short on-site validation:
- robot pass through and return once on this cell
- confirm no scan or dispatch anomaly

## 6. Rollback Plan

If anomaly appears after change:
- restore from `t_chaos_map_node_20260413` snapshot for the affected row

## 7. Reusable Rule

For future cases:
- if mismatch is unique and physical flow is normal, treat as map data consistency defect first
- repair with `backup + single-row update + verification`
- do not over-escalate to code defect unless similar mismatches recur or routing behavior degrades
