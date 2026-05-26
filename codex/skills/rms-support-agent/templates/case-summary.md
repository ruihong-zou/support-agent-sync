# RMS Reusable Case Summary

Use this template when the user confirms that an RMS issue is finished and asks to summarize it into skills.

```markdown
# <Project> - <Short Root Cause>

## Scope

Use this case when:

- <visible symptom>
- <similar object/resource pattern>

## Central Objects

- project:
- incident time:
- robot_id:
- warehouse_job_id:
- robot_job_id:
- task_id / exeTaskId:
- container / shelf:
- station / queue / lane / cell:

## Expected Chain

`upstream/WTS request -> RTS job generation -> robot allocation -> resource/path allocation -> RCS task/exeTask -> dispatch instruction -> robot movement -> callback -> state convergence`

## Actual Chain

1. <last normal event>
2. <earliest abnormal event>
3. <repeated waiting/retry/rejection>
4. <recovery or final state>

## Key Timeline

- `<time>`: <event and evidence>
- `<time>`: <event and evidence>
- `<time>`: <event and evidence>

## Break Point

The chain stopped at:

`<exact layer and transition>`

## Root Cause

The visible symptom is `<symptom>`, but the actual root cause is `<root cause>`.

## Evidence Pattern

Useful log keywords:

- `<keyword>`
- `<keyword>`
- `<keyword>`

Typical DB/config checks:

- `<table/config/resource>`
- `<table/config/resource>`

## Temporary Recovery

- <safe recovery action>

## Long-Term Fix

- <prevention or product/config/process fix>

## Verification

- <end-to-end confirmation>

## Future Recognition Rule

If `<symptom/log pattern>` appears again, first verify `<specific dependency/resource/config>` before treating it as `<misleading symptom>`.
```
