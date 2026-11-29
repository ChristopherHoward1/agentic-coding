# Notes — statusline

## Implementer summary (dispatch 1)

Implemented the opt-in statusline and gate result records. The statusline shows the in-flight unit, stage, next action, gate state, and session cost where applicable. The README and architecture documentation now describe the feature.

Validation passed: `harness gate`, the plan’s demonstration, and all 11 named mutation checks. No acceptance criteria are partially met, and no out-of-scope changes were made.
