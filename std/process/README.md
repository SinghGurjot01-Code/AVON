# std.process

Pure-AVON process control (`v0.6.0`):

- `run_command(cmd: str) -> Result<i64, str>` — executes a child command and returns its exit code.
- `exit(code: i32)` — terminates the current process with the given exit code.
