# Test schemas

| File | Content |
|---|---|
| `alltypes.proto` | proto3 with every kind of field |
| `legacy.proto` | proto2: required fields, defaults, groups, closed enums, also in a oneof, extensions |
| `modern.proto` | edition 2023 with features on file and field level |
| `wellknown.proto` | well-known types, maps and a service |
| `edition2024.proto` | edition 2024, which needs protoc 32; its features do not change the encoding |
| `edition2026.proto` | edition 2026, which needs protoc 36; its features do not change the encoding |
| `enumnames.proto` | edition 2026 with names of enum values that differ in JSON, which needs protoc 36; no reference message |
| `maps.proto` | edition 2023 with features on file level that must not reach map entries; no reference message |
| `presence.proto` | proto2 bytes fields that are set and empty, and a string field, whose UTF-8 proto2 does not verify; no reference message |
| `escapes.proto` | quotes and line breaks in texts that reach the generated code; no reference message |
| `defaults.proto` | proto2 with a default value for every kind of scalar field, and fields without one; no reference message |

`newer.textproto` is a message of `legacy.proto` written with a newer version of its schema.

The `*.textproto` files hold one test message each. `tests/tools/make_reference.py` turns them
into the binary and JSON files in `tests/reference` with the Python library of protocol buffers.
Run it again whenever a file in this folder changes, and commit the result.
