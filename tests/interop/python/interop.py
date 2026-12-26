"""Interop program of the Python library of protocol buffers.

    python interop.py encode REFERENCE_FOLDER OUTPUT_FOLDER
    python interop.py check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER

See tests/interop/README.md for the contract that all languages follow. The
generated modules (*_pb2.py) must be importable; run.sh puts them on the path.

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
"""

import importlib
import pathlib
import sys

from google.protobuf import descriptor_pool, json_format, message_factory

MODULES = ["alltypes_pb2", "legacy_pb2", "modern_pb2", "wellknown_pb2", "maps_pb2", "presence_pb2", "edges_pb2",
           "jsonnames_pb2"]


def message_class(name):
    return message_factory.GetMessageClass(descriptor_pool.Default().FindMessageTypeByName(name))


def read_cases(reference):
    rows = (reference / "manifest.tsv").read_text(encoding="utf-8").splitlines()[1:]
    return [dict(zip(["name", "message", "format", "valid", "reread"], row.split("\t"))) for row in rows if row]


def parse(cls, data, form):
    message = cls()
    if form == "json":
        json_format.Parse(data.decode("utf-8"), message)
    else:
        message.ParseFromString(data)
    return message


def write(target, action):
    """Write what ACTION returns to TARGET, or the error to TARGET with the suffix .error."""
    error_file = target.with_name(target.name.removesuffix(".binpb") + ".error")
    try:
        data = action()
    except Exception as error:  # noqa: BLE001 - every failure is reported
        error_file.write_text(f"{type(error).__name__}: {error}", encoding="utf-8")
        return None
    target.write_bytes(data)
    return data


def encode(reference, output):
    output.mkdir(parents=True, exist_ok=True)
    for case in read_cases(reference):
        cls = message_class(case["message"])
        data = (reference / f"{case['name']}.{case['format']}").read_bytes()
        name = case["name"]
        if case["valid"] != "yes":
            try:
                parse(cls, data, case["format"])
                verdict = "accept"
            except Exception as error:  # noqa: BLE001 - every failure is a rejection
                verdict = f"reject {type(error).__name__}"
            (output / f"{name}.verdict").write_text(verdict, encoding="utf-8")
            continue
        binary = write(output / f"{name}.binpb",
                       lambda: parse(cls, data, case["format"]).SerializeToString(deterministic=True))
        if binary is None:
            continue
        write(output / f"{name}.json",
              lambda: json_format.MessageToJson(parse(cls, binary, "binpb")).encode("utf-8"))
        if case["reread"] != "-":
            reread = message_class(case["reread"])
            write(output / f"{name}.reread.binpb",
                  lambda: parse(reread, binary, "binpb").SerializeToString(deterministic=True))


def check(reference, matlab, output):
    output.mkdir(parents=True, exist_ok=True)
    for case in read_cases(reference):
        name = case["name"]
        if case["valid"] != "yes" or not (matlab / f"{name}.binpb").exists():
            continue
        cls = message_class(case["message"])
        binary = (matlab / f"{name}.binpb").read_bytes()
        write(output / f"{name}.binpb", lambda: parse(cls, binary, "binpb").SerializeToString(deterministic=True))
        if case["reread"] != "-":
            reread = message_class(case["reread"])
            write(output / f"{name}.reread.binpb",
                  lambda: parse(reread, binary, "binpb").SerializeToString(deterministic=True))
        text = (matlab / f"{name}.json").read_bytes()
        write(output / f"{name}.json.binpb", lambda: parse(cls, text, "json").SerializeToString(deterministic=True))


def main():
    for module in MODULES:
        importlib.import_module(module)
    mode, reference, folder = sys.argv[1], pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
    if mode == "encode":
        encode(reference, folder)
    elif mode == "check":
        check(reference, folder, pathlib.Path(sys.argv[4]))
    else:
        raise SystemExit(f"unknown mode {mode}")


if __name__ == "__main__":
    main()
