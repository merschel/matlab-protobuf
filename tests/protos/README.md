# Test schemas

| File | Content |
|---|---|
| `alltypes.proto` | proto3 with every kind of field |
| `legacy.proto` | proto2: required fields, defaults, groups, closed enums, extensions |
| `modern.proto` | edition 2023 with features on file and field level |
| `wellknown.proto` | well-known types, maps and a service |

The `*.textproto` files hold one test message each. `tests/tools/make_reference.py` turns them
into the binary and JSON files in `tests/reference` with the Python library of protocol buffers.
Run it again whenever a file in this folder changes, and commit the result.
