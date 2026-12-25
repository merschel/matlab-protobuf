"""Create the reference files of the tests with the Python library of protocol buffers.

For every test message, the script writes the binary encoding and the JSON text as
the official implementation produces them into tests/reference. The tests of
matlab-protobuf compare the generated MATLAB code with these files, so that they need
neither Python nor protoc at test time.

Usage (protoc and the Python package protobuf must be installed; protoc must know
edition 2026, i.e. be version 36.0 or newer, and the package must match it):

    python tests/tools/make_reference.py

The environment variable PROTOC names a protoc that is not on the path.

Run it again whenever a file in tests/protos changes, and commit the result.

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
"""

import importlib
import os
import pathlib
import subprocess
import sys
import tempfile

from google.protobuf import json_format, text_format

TESTS = pathlib.Path(__file__).resolve().parent.parent
PROTOS = TESTS / "protos"
REFERENCE = TESTS / "reference"

# Text file, proto file and message type of every reference message.
CASES = [
    ("alltypes", "alltypes.proto", "AllTypes"),
    ("legacy", "legacy.proto", "Legacy"),
    ("newer", "legacy.proto", "NewerLegacy"),
    ("modern", "modern.proto", "Modern"),
    ("wellknown", "wellknown.proto", "WellKnown"),
    ("edition2024", "edition2024.proto", "Newer"),
    ("edition2026", "edition2026.proto", "Newer"),
]


def main() -> None:
    REFERENCE.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as generated:
        proto_files = sorted({case[1] for case in CASES})
        subprocess.run(
            [os.environ.get("PROTOC", "protoc"), f"--proto_path={PROTOS}", f"--python_out={generated}", *proto_files],
            check=True,
        )
        sys.path.insert(0, generated)
        for name, proto_file, message_name in CASES:
            module = importlib.import_module(proto_file.replace(".proto", "_pb2"))
            message = getattr(module, message_name)()
            text_format.Parse((PROTOS / f"{name}.textproto").read_text(encoding="utf-8"), message)
            # Deterministic output keeps the entries of maps in a fixed order.
            (REFERENCE / f"{name}.binpb").write_bytes(message.SerializeToString(deterministic=True))
            (REFERENCE / f"{name}.json").write_text(
                json_format.MessageToJson(message, indent=2, sort_keys=False) + "\n", encoding="utf-8"
            )
            print(f"wrote {name}")


if __name__ == "__main__":
    main()
