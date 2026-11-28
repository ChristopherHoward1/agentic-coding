Run /2-implement {{SLUG}}, then /3-review {{SLUG}}. No Owner is present.
This prompt overrides /3-review step 8 and the constitution's full-TRIP grant. Stop after review verdicts are recorded. Never run /4-release or release.sh, push, use gh, or tag.
Run harness agent-exec and harness codex-review in the foreground, never in the background, with the Bash tool's timeout parameter set to 5400000. A print-mode session that ends its turn leaves background jobs orphaned.
Whenever a skill says to escalate to or ask the Owner, write the decision file with three lines, Question:, Recommended:, and Blocked:, then stop.
Decision file: {{DECISION_PATH}}
