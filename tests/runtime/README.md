# tests/runtime

Runtime tests for `runtime/` components (startup, allocators, panic handlers).
In `v0.0.1`, emitted executables have no separate runtime library; runtime behavior (stdout handle retrieval, `WriteFile`, exit code `0`) is covered by `tests/integration/`.
