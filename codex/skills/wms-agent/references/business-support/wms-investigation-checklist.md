# WMS Investigation Checklist

## 1. Anchor The Case

- project or warehouse
- time range
- primary business object
- current symptom

## 2. Rebuild The Expected Chain

- upstream request
- WMS validation
- document creation
- rule or strategy evaluation
- stock or task impact
- downstream sync or callback
- final state convergence

## 3. Check Logs

- last normal log
- earliest abnormal log
- expected next log that is missing
- silent mismatch versus explicit rejection

## 4. Check Database

- main document state
- child document state
- inventory state
- interface records
- retry or duplicate residue

## 5. Check Interfaces

- request payload
- response payload
- callback or ack
- timeout and retry
- idempotency and mapping

## 6. Check Rules And Master Data

- owner and warehouse mapping
- SKU and lot configuration
- location eligibility
- allocation or wave strategy
- status switch, hold rule, and permissions

## 7. Decide Ownership

- WMS
- RMS
- upstream
- downstream
- joint boundary

## 8. Output

- root cause
- temporary recovery
- long-term fix
- verification steps
