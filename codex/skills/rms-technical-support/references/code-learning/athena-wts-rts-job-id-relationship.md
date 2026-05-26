# Athena WTS / RTS Job ID Relationship

## Scope

Use this note when the user asks about:
- `warehouse_job`, `t_warehouse_job`, `t_job`, `robot_job_id`, or why their ids look paired but not equal
- `jobId`, `taskId`, `exeTaskId`, `commCount`, or `task_sequence_id`
- how enums such as `DELIVER_SHELF`, `GO_RETURN`, `GO_DELIVERING`, `GO_FETCH`, or `GO_RETURN` relate to job/task ids
- whether `t_warehouse_job` and `t_job` are one-to-one

For detailed `GO_*` enum-layer meaning, especially `GO_DELIVERING` vs `GO_RETURN`, read `athena-instruction-stage-action-taxonomy.md`.

Code evidence was checked against project code `athena-release-5.7.10.25` from the SS Reno case. Treat it as a code-backed pattern, but verify the same classes in the active project tag when the user supplies a different version.

## Core Conclusion

`t_warehouse_job` and `t_job` are not the same entity.

The practical model is:

```text
WTS warehouse job
  -> one or more warehouse stages
    -> one or more RTS robot jobs
      -> one or more RCS robot tasks
        -> one or more executable tasks / route windows
          -> one or more robot control instruction sequences
```

In simple business scenarios, one `warehouse_job` often corresponds to one `t_job`, so the data can look like a one-to-one pair. That does not mean the ids should be equal or that the schema is designed as strict one-to-one.

The source of truth for database linkage is the relation table:

```text
t_warehouse_job_relation
  warehouse_job_id
  warehouse_job_stage_id
  robot_job_id
```

Never join `t_warehouse_job` and `t_job` by assuming their primary ids are equal. Always go through the relation table, then use `robot_job_id` to find `t_job`.

## Why IDs Look Related But Are Different

Both WTS warehouse jobs and RTS robot jobs may use the same sequence group:

```text
Job.JOB_SEQUENCE_GROUP = "RMS.RTS.JOB"
```

Important consequence:
- `warehouse_job` id and `robot_job_id` can come from the same global id sequence
- they are usually allocated at different moments
- therefore they may look close or paired, but the number values are not supposed to be equal

Example:

```text
warehouse_job id allocated first: 55798212
robot_job_id / t_job.id allocated later: 55798213

relation:
warehouse_job_id=55798212
warehouse_job_stage_id=...
robot_job_id=55798213
```

Support wording:

`They are business-paired records, not the same record. The ids can be adjacent because both are allocated from the RMS.RTS.JOB sequence group, but the code links them through t_warehouse_job_relation rather than id equality.`

## Code Evidence

Key classes and meaning:

- `com.geekplus.athena.engine.wts.factory.AbstractWarehouseJobFactory`
  - creates a `WarehouseJob`
  - sets `job.setJobId(sequenceProvider.nextId(Job.JOB_SEQUENCE_GROUP))`
  - this is the WTS warehouse job id

- `com.geekplus.athena.engine.rts.job.Job`
  - defines `JOB_SEQUENCE_GROUP = "RMS.RTS.JOB"`

- `com.geekplus.athena.engine.box.job.producer.impl.BaseBoxRobotJobProducerImpl`
  - creates `RobotJobAssignData`
  - sets `robotJobAssignData.setRobotJobId(sequenceProvider.nextId(Job.JOB_SEQUENCE_GROUP))`
  - this id later becomes the RTS robot job id

- `com.geekplus.athena.engine.box.rts.job.BoxRobotJobFacadeImpl`
  - `fillRobotJobFields(...)` writes `boxRobotJob.setJobId(jobAssignData.getRobotJobId())`
  - therefore `robot_job_id` should be treated as `BoxRobotJob.jobId`, usually persisted as `t_job.id`
  - `normalGenerateJob(...)` creates `WarehouseJobRelation` with `stage.getJobId()`, `stage.getStageId()`, and `boxRobotJob.getJobId()`

- `com.geekplus.athena.engine.wts.factory.DefaultWarehouseJobRelationFactory`
  - creates relation rows by setting:
    - `warehouseJobId`
    - `warehouseJobStageId`
    - `robotJobId`

- `com.geekplus.athena.engine.wts.job.DefaultWarehouseJobRelation`
  - contains the three fields above
  - hash/equality logic is based on the triple, not on `warehouseJobId == robotJobId`

- `com.geekplus.athena.engine.wts.job.DefaultWarehouseJob`
  - owns `List<WarehouseStage> stages`
  - one warehouse job can contain multiple stages

- `com.geekplus.athena.engine.wts.job.DefaultWarehouseStage`
  - owns `List<Job> boxRobotJobs`
  - `getRobotJobIds()` maps each robot job to `Job::getJobId`
  - `addBoxRobotJob(...)` adds one robot job to the stage if not already present
  - `getCurrentBoxRobotJob()` selects the currently executing job or the latest job

- `com.geekplus.athena.engine.wts.box.composer.AbstractStageComposer`
  - append logic can save another `WarehouseJobRelation` for `jobStage.getJobId()`, `jobStage.getStageId()`, and `currentJob.getJobId()`
  - code comments explicitly mention the case where one `robotJob` corresponds to multiple stages during callback updates

## Relationship Diagram

```mermaid
flowchart LR
  WJ["t_warehouse_job / WarehouseJob<br/>WTS business job"] --> ST["warehouse stage<br/>one business step"]
  ST --> REL["t_warehouse_job_relation<br/>warehouse_job_id + stage_id + robot_job_id"]
  REL --> TJ["t_job / BoxRobotJob<br/>RTS robot job"]
  TJ --> RT["robot task / taskId<br/>RCS task under robot job"]
  RT --> EXE["exeTaskId<br/>executable path or route segment"]
  EXE --> CTRL["commCount / task_sequence_id<br/>robot protocol instruction sequence"]
```

## ID Taxonomy For Support

Use these meanings unless project code proves otherwise:

- `warehouseJobId`: WTS business job id. In some DB exports the column may be named `id` or `job_id`; check the actual schema.
- `warehouseJobStageId`: WTS stage id under the warehouse job.
- `robotJobId`: RTS robot job id. In normal box RTS flow this is the value persisted as `t_job.id`.
- `jobId` in many RTS logs: usually the robot job id, not the WTS warehouse job id. Confirm by nearby log context.
- `taskId`: RCS robot task id under an RTS job.
- `exeTaskId`: executable task id, often one route/action segment under a robot task.
- `commCount` / `task_sequence_id`: robot control instruction sequence number. It is not RMS `taskId` and not `exeTaskId`.
- `DELIVER_SHELF`, `DELIVER_BOX`, `DELIVER_CONTAINER`: type/business enum; not an id.
- `GO_FETCH`, `GO_DELIVERING`, `GO_RETURN`, `GO_SOMEWHERE_TO_STAY`: stage/action/instruction enum depending on code context; not an id.

## Query Pattern

When the user gives a `warehouse_job` id:

```sql
select *
from t_warehouse_job_relation
where warehouse_job_id = ?;
```

Then inspect robot jobs:

```sql
select *
from t_job
where id in (
  select robot_job_id
  from t_warehouse_job_relation
  where warehouse_job_id = ?
);
```

Then inspect stages:

```sql
select *
from t_warehouse_job_stage
where id in (
  select warehouse_job_stage_id
  from t_warehouse_job_relation
  where warehouse_job_id = ?
);
```

If table names differ by project version, preserve the same logical join:

```text
warehouse job -> relation -> warehouse stage + robot job
```

## Troubleshooting Rules

When the user says "`t_job` and `t_warehouse_job` look one-to-one":
- agree that the current business data may be one-to-one
- clarify that code still treats them as separate objects
- explain that ids can be close because they come from the same sequence group
- use relation rows to prove the actual mapping

When the user sees multiple rows:
- one `warehouse_job_id` to multiple `robot_job_id` can be normal in multi-stage, retry, split, append, or recovery flows
- one `robot_job_id` linked to multiple stage ids can also exist in append-style flows
- do not call it dirty data without checking stage type, callback flow, and relation creation logs

When explaining `DELIVER_SHELF` / `GO_RETURN`:
- say they describe "what the task/action is", not "which record it is"
- use ids to identify records and enums to identify lifecycle meaning
- for route replay and control tables, anchor on `jobId + taskId + exeTaskId + commCount`

## Common Support Explanation

Use this concise answer when needed:

`t_warehouse_job is the WTS business job, t_job is the RTS robot execution job. In simple scenarios they often form a business one-to-one pair, but they are not the same row and their ids do not need to be equal. The code allocates both from the RMS.RTS.JOB sequence group, so ids may look close. The real mapping is t_warehouse_job_relation.warehouse_job_id -> robot_job_id, and robot_job_id is the t_job.id in the normal box RTS flow.`
