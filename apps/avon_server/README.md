# AVON Server (`v2.0.0`)

Lightweight HTTP/1.1 + JSON backend service written in pure AVON (`std.http`, `std.net`, `std.json`, `std.env`, `std.time`).

## Routes
- `GET /health` — `{"status":"ok","service":"avon_server","version":"2.0.0"}`
- `GET /info` — JSON service metadata
- `POST /echo` — echoes request body back as JSON/text
- Any other route — HTTP `404` JSON error

## Usage
```powershell
avon_server --port 8080 --requests 100
avon_server --self-test
```
