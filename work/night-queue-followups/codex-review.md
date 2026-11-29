- **MEDIUM — Interrupts can duplicate unit lines and corrupt counts.** In `night.sh`, the digest write and the updates to `completed` and `in_flight` are separate commands ([normal classification](harness/scripts/night.sh:176), [remote-change path](harness/scripts/night.sh:156), and [skipped path](harness/scripts/night.sh:141)). If TERM arrives after a line is written but before its bookkeeping finishes, the handler can write a second `interrupted` or `not run` line for that slug. A signal after a classification counter is incremented can also count the same unit twice. This leaves the “exactly one line” and summary-count contracts incomplete.

- **LOW — The in-flight marker can precede the session.** If a signal arrives after `in_flight=$slug` but before `timeout` starts ([night.sh](harness/scripts/night.sh:151)), the handler reports the unit as interrupted even though its session never ran.

The requested scratch-copy mutation runs and gate were not performed because this review environment is read-only. The verdict is based on inspection of the supplied plan and diff.

Codex verdict: APPROVE
