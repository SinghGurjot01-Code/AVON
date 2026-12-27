# AVON Store (`v2.0.0`)

Lightweight append-only persistent key-value storage engine written in pure AVON (`std.fs`, `std.env`, `std.crypto`).

## Commands
```powershell
avon_store set   <db_file> <key> <value>
avon_store get   <db_file> <key>
avon_store del   <db_file> <key>
avon_store keys  <db_file>
avon_store compact <db_file>
avon_store stats <db_file>
```

WAL line format: `SET\t<key>\t<value>\n` and `DEL\t<key>\n` (keys/values should not contain tabs or newlines).
