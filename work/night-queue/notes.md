# Notes: night-queue

## Implementer summary (dispatch 1)

Implemented the night queue runner, prompt, configuration, and documentation. The runner validates units before starting, runs sessions through review, classifies their outcomes, and writes a digest outside the repository.

`harness gate` passed, and the plan’s demonstration passed under `bash -e`.

**The work unit is not complete:** the hermetic tests cover several refusals and outcomes, but not every acceptance criterion. The required mutation checks were not performed, so no refusal or classification guard has been mutation-verified. The real-session check remains assigned to the orchestrator.
