# `std.json`

Pure-AVON JSON document parser, typed `JsonValue` enum view, and serializer (no language-level `Any` or runtime reflection).

- `parse(input: str) -> Result<JsonDoc, str>`
- `doc.root_id() -> i64`, `doc.root_value() -> JsonValue`, `doc.value(id: i64) -> JsonValue`
- `doc.get(obj_id: i64, key: str) -> Option<i64>`, `doc.at(arr_id: i64, index: i64) -> Option<i64>`, `doc.len(id: i64) -> i64`
- `doc.stringify() -> str`

Current subset (`v1.9.0`): `null`, booleans, signed 64-bit integers, UTF-8 strings (`\"`, `\\`, `\/`, `\b`, `\f`, `\n`, `\r`, `\t`), arrays, and objects (max nesting depth `64`). Floating-point JSON numbers return an explicit `Result::Error`. Strings returned by `doc.value(...)` are zero-copy views into `doc`'s owned buffer (freed automatically via `Drop`).
