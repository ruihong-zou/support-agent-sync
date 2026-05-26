# Athena DB Baseline 3.5.8

Use this file as a baseline reference for RMS troubleshooting when the project is on Athena 3.5.x or the user says the database is close to 3.5.8.

Source used for this summary:
- local export: Athena DB 3.5.8 HTML document from the user's Downloads folder
- database name: `athena`
- document version: `3.5.8`
- table count in export: `102`

Do not treat this file as exact truth for every project. Use it to accelerate investigation, then align to the actual project version, SQL results, and code.

## Core Execution Model

The strongest DB troubleshooting baseline in this version is:

`external/upstream message -> t_warehouse_job -> t_robot_task -> t_robot_exe_task -> business-specific task table -> callback/message convergence -> monitoring/efficiency evidence`

This is an inference from the export structure and field names. The exact linking logic may still depend on code and runtime behavior.

## Main Tables To Check First

### `t_warehouse_job`

Business-level job table. Start here when the symptom is "task not generated", "job stuck", "upstream sent request but RMS did not move", or "business and execution state diverged".

Key fields:
- `id`: business job id
- `parent_job_id`: parent-child relation between jobs
- `job_business_type`: `INBOUND`, `OUTBOUND`, `PICKING`, `RELOCATION`
- `job_type`
- `job_status`
- `priority`
- `business_sequence`
- `optional_robot_ids`
- `optional_robot_types`
- `allocation_strategy`
- `cancel_mode`
- `cancel_action`
- `job_source_type`
- `host_task_id`: upstream task id
- `box_codes`
- `received_time`, `start_time`, `done_time`
- `sense_type`
- `last_rts_callback_msg_id`
- `job_instruction`
- `parent_wh_stage_id`
- `job_level`

Troubleshooting use:
- verify whether the business job exists at all
- check whether the status progressed logically
- check whether robot or robot-type constraints were injected at the job layer
- check whether the upstream task id exists and whether multiple child jobs were created

### `t_robot_task`

RMS task table. Use when the business job exists but execution did not start, got assigned incorrectly, was canceled unexpectedly, or got stuck between business state and executable instructions.

Key fields:
- `task_id`
- `task_source_type`
- `task_type`
- `task_status`
- `task_action`
- `task_phase`
- `robot_id`
- `workstation_id`
- `charger_id`
- `shelf_code`
- `box_code`
- `create_time`, `allocate_time`, `update_time`
- `priority`
- `business_sequence`
- `start_cell_code`, `end_cell_code`, `end_area_id`
- `multi_end_cell_codes`
- `optional_robot_ids`, `optional_robot_types`
- `is_continue`
- `parent_task_id`
- `is_binding_station`
- `is_cancel`
- `cancel_action`
- `elevator_id`
- `current_floor`, `target_floor`
- `task_need_cancel`, `action_need_cancel`
- `header`, `ext`

Troubleshooting use:
- confirm whether RMS task creation happened after job creation
- verify whether a robot was actually assigned
- inspect whether the task is waiting on station binding, elevator, or cancellation flags
- use `task_phase` plus `task_status` to separate symptom from actual stage of blockage

### `t_robot_exe_task`

Executable instruction table. This is often the real break point when the user says "task assigned but robot not moving", "path blocked", "elevator blocked", or "robot waiting".

Key fields:
- `id`
- `task_id`
- `instruction`
- `exe_status`
- `robot_id`
- `start_cell_code`, `end_cell_code`
- `multi_end_cell_codes`
- `create_time`, `execute_time`, `update_time`
- `cancel_flag`
- `wait_cell_code`, `need_wait_cell_codes`
- `workstation_id`
- `charger_id`
- `elevator_id`
- `elevator_entry_cell_code`
- `elevator_cell_code`
- `shelf_code`, `box_code`, `lattice_code`
- `turn_shelf_at_end`, `needed_shelf_turn_angle`, `turn_cell_codes`
- `rise_board`, `lattice_height`, `grasp_dir`
- `recycle_robot_task`
- `pallet_lattice_code`
- `package_count`
- `ext1`, `ext2`
- `belt_pos`, `drop_dir`
- `last_go_return_flag`
- `is_completed_in_advance`
- `needed_robot_turn_angle`
- `parent_exe_task_id`

Troubleshooting use:
- find whether executable instructions were actually generated
- distinguish assignment success from instruction generation success
- inspect waiting points and elevator dependency directly
- use `instruction` + `exe_status` as the most direct DB hint for path/execution break points

## Business-Specific Task Tables

These often hold the concrete shape of the work after `t_robot_task` exists.

### `t_robot_transport_task`

Fields include:
- `task_id`
- `task_status`
- `robot_id`
- `charger_id`
- `workstation_id`
- `shelfCode`
- `start_point_x`, `start_point_y`
- `end_point_x`, `end_point_y`
- `multi_end_points`

Use when the issue is specifically about transport/move tasks and you need origin/destination coordinates or subtype-specific state.

Other subtype tables exist in the export and may be relevant depending on the project:
- `t_robot_box_task`
- `t_robot_common_task`
- `t_robot_shelf_task`
- `t_robot_sorting_task`
- `t_robot_forklift_task`
- `t_robot_roller_task`
- `t_robot_maintain_task`

## Message / Callback / Upstream Convergence

### `t_api_msg`

Generic request/response/callback message table.

Key fields:
- `client_code`
- `warehouse_code`
- `channel_id`
- `cycle_id`
- `span_id`
- `version`
- `source_type`
- `remote_addr`
- `msg_type`
- `content`
- `header_clz`
- `body_clz`
- `call_times`
- `status`
- `create_time`, `update_time`

Use when:
- the user says upstream already sent a request
- you need to prove whether RMS received the message at all
- you need correlation evidence across one request/response cycle

### `t_api_callback_msg`

Callback send-state table.

Key fields:
- `request_id`
- `task_id`
- `channel_id`
- `channel_type`
- `client_code`
- `warehouse_code`
- `version`
- `msg_type`
- `content`
- `status`: `0` unsent, `1` success, `2` fail
- `retry_times`
- `success_channel_ids`
- `fail_channel_id`
- `error_desc`
- `create_time`, `update_time`

Use when:
- the physical execution appears complete but logical closure did not converge
- the user suspects callback failure or duplicate retry behavior
- RMS and upstream state are inconsistent

## Map / Station / Elevator / Config Constraints

### `t_base_map_station`

Important for station blockage, queueing, single-point station behavior, and binding logic.

Key fields:
- `station_id`
- `cell_code`
- `type`
- `layout`
- `place`
- `stop_loc`
- `binding`
- `binding_mode`
- `queue_size`
- `wait_cell_number`
- `robot_stay`
- `deliver_cell_codes`
- `is_working`
- `belt_direction`
- `host_code`
- `floor_id`

Troubleshooting use:
- verify whether the station is enabled
- inspect queue capacity and waiting-point configuration
- check whether station binding mode creates a waiting symptom
- check whether the external station code maps correctly

### `t_base_map_elevator`

Very small table, mainly identity-level mapping:
- `elevator_id`
- `map_id`

### `t_base_map_elevator_item`

This is the more operational elevator table.

Key fields:
- `elevator_id`
- `entry_wait_num`
- `entry_queue_num`
- `index_z`
- `index_x`, `index_y`
- `cell_code`

Troubleshooting use:
- inspect the configured waiting point before elevator entry
- inspect the queue split point before elevator entry
- verify whether a floor is actually configured for that elevator
- confirm the entry cell for the problem floor

### `t_base_param_config`

Global/system configuration table.

Key fields:
- `group_code`
- `code`
- `value`
- `scope`
- `tags`
- `required`
- `immediate`
- `status`
- `descr_i18n_code`

Troubleshooting use:
- verify strategy switches or runtime flags
- check whether a config is disabled and therefore falling back to default behavior
- verify whether a config change should have been immediate or restart-only

### `t_base_code_mapping`

External-to-RMS mapping table.

Key fields:
- `host_code`
- `shelf_code`
- `station_id`
- `charger_id`
- `robot_id`
- `cell_code`
- `lattice_code`
- `box_code`
- `index_x`, `index_y`, `index_z`
- `type`

Troubleshooting use:
- resolve mismatch between upstream codes and RMS internal objects
- confirm station / shelf / charger / robot / cell mapping
- check whether the issue is actually a mapping problem rather than a dispatch problem

### `t_base_box`

Useful for box-based flows.

Key fields:
- `box_code`
- `place_lattice_code`
- `current_lattice_code`
- `warehouse_id`
- `robot_id`
- `box_heat`

### `t_base_shelf`

Useful for shelf-based flows and historical residue.

Key fields:
- `shelf_code`
- `class_code`
- `shelf_type`
- `status`
- `location_x`, `location_y`, `location_z`
- `placement_x`, `placement_y`, `placement_z`
- `angle`
- `robotId`
- `temperature`
- `location_code`
- `placement_code`
- `state`: `0` normal, `1` locked

Troubleshooting use:
- confirm whether the shelf is already bound to a robot
- inspect whether the shelf is in a locked state
- compare real-time location and home location for return/residue issues

### `t_robot_config`

Eligibility and robot capability baseline.

Key fields:
- `robot_id`
- `robot_type`
- `size_types`
- `class_codes`
- `warehouse_id`
- `status`

Troubleshooting use:
- confirm whether the robot type fits the task
- confirm whether the robot is disabled/pre-disabled
- verify whether size/class restrictions filtered out expected robots

## Monitoring / Efficiency / Timeline Reconstruction

### `t_stat_robot_poll`

Use this as a timeline evidence table for robot-side execution context.

Key fields:
- `robot_id`
- `shelf_code`
- `task_id`
- `exe_task_id`
- `task_type`
- `exe_task_type`
- `onload_flag`
- `new_shelf_flag`
- `start_time`
- `complete_time`
- `start_point`, `end_point`
- `distance`
- `instruction`
- `path`
- `pos`
- `power_percent`
- `stop_time`
- `station_id`
- `stop_count`

Troubleshooting use:
- reconstruct whether the robot physically executed part of the plan
- inspect path, stop time, battery, and stop count
- separate "not dispatched" from "dispatched but blocked/stopped"

### `t_task_efficiency_log`

Large-task timeline table.

Key fields:
- `task_id`
- `task_type`
- `robot_id`
- `shelf_code`
- `box_code`
- `task_status`
- `new_time`
- `receive_time`
- `assigned_time`
- `executing_time`
- `completed_time`
- `canceled_time`
- `workstation_id`
- `charger_id`
- `task_phase_infos`

Troubleshooting use:
- quickly see whether the task ever reached `assigned`, `executing`, `completed`, or `canceled`
- compare timestamps against logs to find the first divergence

### `t_exe_task_efficiency_log`

Subtask timeline table.

Key fields:
- `task_id`
- `exe_task_id`
- `instruction`
- `exe_status`
- `new_time`
- `ready_to_send_time`
- `send_time`
- `received_time`
- `executing_time`
- `path_blocked_time`
- `completed_time`
- `canceled_time`
- `path`
- `block_time`
- `robot_id`
- `workstation_id`
- `charger_id`

Troubleshooting use:
- determine whether an executable instruction was created but never sent
- distinguish `send` vs `received` vs `executing` vs `path_blocked`
- find whether the visible symptom is downstream of an earlier instruction-stage break

### `t_unit_time_monitor`

Useful for exception monitoring and queue snapshots.

Key fields:
- `monitor_type`
- `start_time`, `end_time`, `duration`
- `machine_id`
- `queuing_robot_ids`
- `task_ids`
- `exe_task_ids`

Use when:
- the user reports robot abnormal stop or long queueing
- you need a compressed monitoring view rather than only raw logs

### `t_robot_event`

Robot event telemetry with pose, orientation, battery, lifter state, task mode, and motion mode.

Useful when:
- the user says the robot stopped but task state alone is not enough
- you need to separate robot fault/telemetry symptom from RMS scheduling/root cause

## High-Value Troubleshooting Heuristics For 3.5.8

### 1. Start from the highest confirmed layer, then descend

If the upstream request is confirmed:
- verify `t_api_msg`
- verify `t_warehouse_job`
- verify `t_robot_task`
- verify `t_robot_exe_task`
- then inspect subtype tables, callbacks, and monitoring

### 2. Treat `t_robot_exe_task` as the first DB break point for "assigned but not moving"

If `t_robot_task` exists and looks assigned, but `t_robot_exe_task` is missing or stuck at an early `exe_status`, the visible symptom is downstream of instruction generation rather than robot motion.

### 3. Use efficiency tables for timeline compression

When logs are huge, use:
- `t_task_efficiency_log`
- `t_exe_task_efficiency_log`
- `t_stat_robot_poll`

to quickly locate the last normal timestamp and the missing next stage.

### 4. Station and elevator queueing are partly configuration-driven in this version

There is no obvious generic queue table in this export. Queueing behavior is partly encoded in:
- `t_base_map_station.queue_size`
- `t_base_map_station.wait_cell_number`
- `t_base_map_elevator_item.entry_wait_num`
- `t_base_map_elevator_item.entry_queue_num`
- monitoring/log/runtime state

### 5. Generic resource-lock evidence is not obvious in this export

There is no obvious generic `lock` or `resource` table name in the 3.5.8 export. For stale resource or unreleased occupancy issues, rely on:
- task/exe task state
- shelf state
- station/elevator config
- monitoring tables
- logs
- code, if the data still does not explain the residue

### 6. Direct `warehouse_job -> robot_task` linkage is not explicit in the export

There is no obvious `warehouse_job_id` field in the core robot task tables shown here. In this version, the linkage may rely on:
- business creation logic in code
- timing correlation
- `host_task_id`
- request headers/ext fields
- business-specific subtype tables

Treat this as a version-specific caution during DB-only analysis.

## When To Ask For More Than DB

DB alone may be insufficient when:
- the user suspects task generation conditions in code
- the issue looks like an unreleased in-memory/resource state
- logs show rejection reason without a matching table state
- the project version differs from 3.5.8
- the direct linkage between job and task is hidden in code

In those cases, move in this order:
1. logs
2. SQL / DB state
3. config / map / endpoint evidence
4. version-specific Athena code
