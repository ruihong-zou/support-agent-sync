# Athena 5.9 Frontend Code Map

Baseline frontend artifact: `RMS_frontend_athena-fe-release-5.9.0.21`.

Current local material contains built Vite output rather than full readable Vue source:
- `package.json` exists and identifies RMS FE version `5.9.0`.
- Runtime build is under `rms_build`.
- Main built assets are under `rms_build/assets`.
- Framework stack from `package.json`: Vue 3, Vite, Element Plus, Pinia, vue-router, axios, echarts, Geek map components.

## Support Use

Use the frontend artifact only when the incident involves:
- RMS UI display mismatch
- playback or map visualization
- tool page request behavior
- frontend-only alarm/voice/static asset behavior
- whether a UI page is likely available in the deployed artifact

Do not use minified frontend chunks as primary evidence for execution RCA. For production execution issues, backend logs and DB remain authoritative.

## Useful Artifact Signals

Observed built asset names include:
- `mapProd-*.js`, `rmsMap2d.min-*.js`, `vender.map2d-*.js`, `mapSocket.min-*.js` for map/playback/2D visualization support.
- `chargeStrategy-*.js`, `businessStrategy-*.js`, `functionalStrategy-*.js`, `generalStrategy-*.js` for strategy UI pages.
- device and robot static assets such as `robot-*.png`, `elevator*.png`, `charging*.png`, `conveyor*.png`.

These names can help confirm that the build contains related pages/assets, but they are not enough to prove backend behavior.

## Backend Controllers Usually Behind Support UI

When UI pages or tools are involved, first map the page to backend controller behavior:
- Job/trace pages: `athena-manager/.../engine/tools/job/JobTraceController.java`, `JobToolController.java`
- Path dispatch tools: `athena-manager/.../engine/tools/path/dispatch/PathDispatchController.java`
- Path planning relay/stat tools: `athena-manager/.../engine/tools/path/planning/PathPlanRelayController.java`
- Log extraction: `athena-manager/.../engine/tools/log/LogExtractController.java`
- Map tools: `MapCellToolsController`, `MapAreaToolController`
- Device/elevator/DCC tools: `DccToolsController`, `ElevatorToolController`, `DccLogService`

If the user reports a UI issue but only provides backend logs, ask for one of:
- screenshot with exact page/action
- browser HAR or request URL
- full frontend source for this tag if source-level analysis is required

