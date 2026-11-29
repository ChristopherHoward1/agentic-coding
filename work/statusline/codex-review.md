- **HIGH — The gate now effectively requires `jq` even though it is documented as optional.** [test-scripts.sh](/Users/cboyfly/Documents/repos/agentic-coding/harness/tests/test-scripts.sh:3487) unconditionally expects cost output in most new statusline cases. On a machine without `jq`, the statusline correctly omits the cost, but those cases fail; the gate runs this suite, so `harness gate` fails on an otherwise supported installation. Skip or adapt the cost-dependent cases when `jq` is unavailable, while retaining the explicit no-`jq` test.

Codex verdict: REQUEST CHANGES
