# WMS Slow System Analysis Method

Use this method when users report that the whole WMS is slow and you have evidence from multiple layers, especially:

- `atop`
- `mysql-slow.log`
- business logs such as `beetle`, `apollo-station`, `apollo-task`, or other WMS services

## Goal

Do not jump from a screenshot to a root cause.

Reconstruct the chain in this order:

1. host pressure
2. database pressure
3. business impact
4. ownership and likely root cause

## Recommended Sequence

### 1. `atop` First

Use `atop` to answer:

- what time range the file covers
- whether CPU, memory, swap, or I/O was abnormal
- whether the issue started in the reported window or was already present earlier

What to conclude from `atop`:

- if memory is high but stable for a long time, say "long-running high pressure", not "sudden collapse"
- if swap, OOM, or allocation stall is missing, avoid overstating memory evidence
- if load is elevated but the host has many CPUs, do not call it CPU saturation too quickly

Output from this step:

- host abnormality yes or no
- exact time window
- whether the pressure is sudden or pre-existing

### 2. `mysql-slow.log` Second

Use slow log to answer:

- is the database really slow in the same window
- which SQL pattern dominates total cost
- is the slowness caused by scan cost or lock wait
- is it isolated or continuous

Check:

- repeated fingerprints
- total time consumed by each fingerprint
- per-query `Query_time`
- `Rows_examined`
- `Lock_time`
- time distribution in the incident window

Interpretation:

- high `Query_time` with very low `Lock_time` usually means expensive scan or bad execution path, not lock contention
- one repeated SQL consuming most total time is usually more important than scattered one-off slow queries
- slow `commit` with `rows_examined=0` may indicate general DB pressure or commit/flush slowdown

Output from this step:

- dominant SQL pattern
- whether slowness is continuous in the reported window
- whether DB slowness can plausibly explain the system symptom

### 3. Business Logs Third

Use business logs to answer:

- how the slowness surfaces in API and workflow behavior
- whether services still respond or already fail
- whether users see timeout, retry, duplicate submission, or state mismatch

Typical evidence:

- API request cost jumps from milliseconds to seconds or tens of seconds
- request status remains `200`, but response time becomes abnormal
- worker threads or strategy threads show `TimeoutException`
- front-end or station side starts sending duplicate messages or duplicate tasks
- business callbacks still continue, meaning service is degraded rather than fully down

Interpretation:

- if API remains `200` but cost becomes `20s+`, the service is degraded, not healthy
- repeated business thread timeouts show functional impact beyond a pure monitoring anomaly
- repeated duplicate task or repeated front-end request messages often mean timeout or delayed response caused a retry or re-send

Output from this step:

- exact business symptom
- whether the system is degraded or broken
- which workflow is most affected

## How To Combine The Three Layers

Use the combined logic below:

- `atop` says whether the host is under pressure
- `mysql-slow.log` says whether DB slowness is real and what is causing it
- business logs say whether users and workflows are already impacted

Preferred wording:

- if all three align, state the chain clearly:
  `host/DB pressure -> slow SQL -> API/workflow slowdown -> user-visible system lag`
- if `atop` is weak but slow log and business logs are strong, do not force a host root cause
- if `atop` is strong but slow log is weak, check middleware, JVM, GC, or external dependencies next

## Common Mistakes To Avoid

- treating a high memory screenshot as proof that the problem started at that exact minute
- blaming locks when `Lock_time` is tiny and `Rows_examined` is huge
- stopping at slow SQL without checking whether business threads actually timed out
- blaming RMS when the slow symptom already exists in WMS API and DB layers

## Default Response Structure

### 1. Time Alignment
State the server timezone and align `atop`, slow log, and business logs to one window.

### 2. `atop` Findings
State whether host pressure exists and whether it is sudden or long-running.

### 3. MySQL Findings
State the dominant slow SQL and whether DB slowness is scan-driven or lock-driven.

### 4. Business Log Findings
State the visible impact on API, workflow, timeout, retry, or duplicate actions.

### 5. Cross-Layer Break Point
State the most likely chain from infrastructure to business symptom.

### 6. Conclusion
State whether the issue is mainly:

- host resource pressure
- DB slow SQL
- application logic
- mixed pressure with DB as the main bottleneck
