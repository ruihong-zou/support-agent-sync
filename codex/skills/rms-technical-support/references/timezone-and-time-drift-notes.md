# Timezone And Time Drift Notes

Use this note when the reported incident time does not match the uploaded log timeline, especially for overseas projects such as `UK_GOOD`.

## Core Reminder

If the user-provided robot id, task id, or symptom looks reasonable but the reported time does not match the logs, do not assume the object is wrong first.

Check whether:
- the project is overseas and the site time differs from the log server time
- the incident was described in local site time but logs are stored in another timezone
- the user copied the right task ids but the wrong hour window
- the exported log file range does not align to the incident timezone

## Support Behavior

When a mismatch appears:
- treat timezone difference as a high-priority hypothesis
- explicitly mention the possibility of timezone offset before asking the user to replace all identifiers
- ask for either:
  - the site timezone
  - the log timezone
  - a corrected absolute timestamp
  - or the exact log file name that should contain the incident

## Practical Rule

If:
- object ids look plausible
- but the stated time window does not hit in logs

then request time correction before doing broad speculative searches.

## Example Learned

Project pattern:
- `UK_GOOD`

Learned support lesson:
- logs may be correct but the reported incident time may be shifted because of timezone difference
- this can make a valid robot/task pair appear "missing" in the current hour's log

## Escalation Priority Update

Before asking for SQL or code, first confirm:
1. whether the incident time is site local time or log server time
2. whether the project has a timezone offset from the support engineer's assumed time
3. whether the uploaded log files cover the corrected hour window
