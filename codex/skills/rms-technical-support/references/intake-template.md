# RMS Issue Intake Template

Use this template when the user has not yet provided enough context to troubleshoot an RMS issue.

## Required

- `Issue summary`: one sentence on the visible symptom
- `Time range`: start and end time of the incident
- `Primary object`: `robot_id` / `task_id` / `job_id` / `container_code` / `station_id` / `elevator_id`

## Preferred Logs

- task generation
- dispatch or assignment
- path planning
- queue or station allocation
- elevator allocation
- robot state polling
- callback reception and persistence
- timeout, retry, reject, or exception logs

## Preferred Data

- task/job current state
- robot current state
- binding relation between robot and task/job
- resource lock/allocation rows
- upstream/downstream correlation state
- historical unfinished records that may block current flow

## Useful Project Context

- related code path or module name
- version-specific table differences
- relevant config, endpoint, map, queue, or elevator strategy

## Minimal Ask Example

`Please provide the issue time, one primary object ID, the surrounding logs, and the current DB state for task/job/robot/resource rows.`
