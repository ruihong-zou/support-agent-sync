# WMS Agent Response Playbooks

Use this file for recurring support response patterns.

## User Says "I Still Do Not Understand"

Switch from RCA mode to explanation mode.

Do:

- explain one concept at a time
- translate SQL/table names into business objects
- say what matched and what did not match
- avoid introducing new hypotheses unless needed
- end with the exact fix or next verification

Default structure:

1. short answer
2. what the SQL/screenshot is checking
3. which field is decisive
4. why the result caused the symptom
5. what change fixes it

## SQL Explanation

Explain SQL by table role, not SQL grammar first.

Example pattern:

- `t_picklist_container`: package/container header
- `t_picklist_container_detail`: package detail lines
- `t_pick_order`: order-level data such as shop, carrier, wave, order number
- `t_pick_order_detail`: order detail and SKU relation
- `t_base_sku`: SKU master data and category ids
- `t_base_wares_type`: product category dictionary
- strategy/config table: decides final label, sorting key, route, or grouping output

Then explain:

- why this SQL was run
- what it proves
- what it does not prove

## `No sorting key` / Label Rule Mismatch

Use this pattern when a label prints `No sorting key` but the package contents look correct.

Core explanation:

- package contents can match a product category or rule id
- label sorting key usually requires a full strategy match
- full strategy may include wave group, shop, carrier, category, priority, and sorting fields
- if category matches but a required dimension is missing, the system falls back to `No sorting key`

Evidence chain:

`container_code_seq -> picklist_container_id -> order/SKU/category -> strategy row -> missing condition -> label fallback`

Helpful wording:

`The SKU/category is not wrong. The strategy match is incomplete. The system found the category part, but it did not find a complete sorting-key rule for the required carrier/sort dimension, so it printed the default fallback text.`

## Whole-System Slowness

Use this pattern for WMS global slowness.

Evidence chain:

`atop -> mysql-slow.log -> business logs`

Interpretation:

- `atop`: host pressure and whether it is sudden or long-running
- `mysql-slow.log`: dominant slow SQL, scan vs lock, continuity in incident window
- business logs: user-visible impact through API cost, timeout, duplicate message, degraded workflow

Preferred conclusion:

`The system was degraded but not fully down. The strongest direct bottleneck is DB pressure if slow log shows repeated high Query_time, huge Rows_examined, and tiny Lock_time.`

Avoid:

- saying memory screenshot alone proves root cause
- blaming locks when `Lock_time` is tiny
- stopping at slow SQL without proving business impact

## Code Entrypoint Mapping

Use this pattern when the user asks where to inspect frontend or backend code.

Order:

1. start from log class, request URL, table name, or stack trace
2. open `wms-agent/references/business-support/code-learning/wms-code-learning-index.md`
3. choose backend map, frontend map, or log-to-code entrypoint
4. inspect only the controller/service/mapper/component around the evidence

Common anchors:

- `RequestLogFilter`
- `OutOrderUploadServiceImpl`
- `ReceiptStrategyRealizeServiceImpl`
- `StationMsgRcvr`
- `WorkStationController`
- `RobotTaskCallbackFacadeImpl`
- `/beetle/api_v1/pickwork/queryPickOrder`
- `t_inventory_transactional`

## Customer-Facing Explanation

When asked to reply to customer or field:

- avoid internal uncertainty unless evidence is incomplete
- describe symptom, reason, and solution plainly
- separate temporary correction from long-term prevention
- include verification steps

Default shape:

```text
We checked the package/order/SKU/rule data.
The package contents are correct.
The issue is caused by an incomplete WMS strategy/config match.
After adding or correcting the missing rule condition, the label should print the expected value.
Please reprint one affected label and verify the sorting key.
```
