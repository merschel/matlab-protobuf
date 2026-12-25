"""Build the reference inputs of the interop tests from tests/interop/cases.

For every row of cases/manifest.tsv the script writes one input file into the
reference folder: <case>.binpb for binary cases and <case>.json for JSON cases.
Text cases are encoded by protoc, hand-made bytes are read from their .hex file,
and generated cases are built here. It also writes reference/manifest.tsv, the
only file that the programs of the languages read:

    case  message  format  valid  reread

format is binpb or json; valid is "yes" for inputs that every reader must
accept and "verdict" for inputs that may be invalid; reread is a second type
that reads the bytes of the other side once more, or "-".

Usage (only the standard library of Python and protoc are needed):

    python3 tests/interop/build_reference.py [PROTOC] [OUTPUT_FOLDER]

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
"""

import pathlib
import subprocess
import sys

INTEROP = pathlib.Path(__file__).resolve().parent
PROJECT = INTEROP.parent.parent
CASES = INTEROP / "cases"
PROTO_PATHS = [PROJECT / "tests" / "protos", INTEROP / "protos"]
PROTO_FILES = ["alltypes.proto", "legacy.proto", "modern.proto", "wellknown.proto", "maps.proto",
               "presence.proto", "edges.proto", "jsonnames.proto"]


def varint(number: int) -> bytes:
    out = bytearray()
    while True:
        byte = number & 0x7F
        number >>= 7
        if number:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


def length_delimited(field: int, payload: bytes) -> bytes:
    return varint(field << 3 | 2) + varint(len(payload)) + payload


def text_string(data: bytes) -> str:
    """Bytes as a string literal of the protobuf text format."""
    return '"' + "".join(f"\\{byte:03o}" for byte in data) + '"'


def generate(name: str) -> tuple[str, bytes]:
    """A generated case: ("text", text format) or ("bytes", raw bytes)."""
    if name == "large_lists":
        count = 100_000
        sint64 = ", ".join(str((-1) ** k * k * 92233720368547) for k in range(count))
        doubles = ", ".join(repr(k * 0.25 - 12345.5) for k in range(count))
        strings = ", ".join(f'"s{k}"' for k in range(10_000))
        fixed64 = ", ".join(str(k * 184467440737095) for k in range(count))
        return "text", (f"r_sint64: [{sint64}]\nr_double: [{doubles}]\nr_string: [{strings}]\n"
                        f"r_fixed64: [{fixed64}]\nr_bool: [{', '.join(['true', 'false'] * (count // 2))}]\n")
    if name == "deep_nesting":
        depth = 90
        text = "id: 90"
        for level in range(depth - 1, 0, -1):
            text = f"id: {level} children {{ {text} }}"
        return "text", f"f_nested {{ {text} }}\n"
    if name == "big_payload":
        blob = bytes(k % 256 for k in range(1 << 20))
        text = ("é" * 100_000 + "\U0001F600" * 1_000).encode("utf-8")
        return "text", f"blob: {text_string(blob)}\ntext: {text_string(text)}\n"
    if name == "many_map_entries":
        entries = "\n".join(f'by_int32 {{ key: {k * 7919 - 5_000_000} value: "{k}" }}' for k in range(10_000))
        more = "\n".join(f'by_string {{ key: "k{k}" value: "\\00{k % 8}" }}' for k in range(1_000))
        return "text", entries + "\n" + more + "\n"
    if name == "nesting_150":
        # AllTypes.f_nested holds Nested.children, 150 messages deep in all.
        inner = b""
        for _ in range(149):
            inner = length_delimited(3, inner)
        return "bytes", length_delimited(18, inner)
    if name in ("groups_100", "groups_101"):
        depth = int(name.split("_")[1])
        return "bytes", varint(203 << 3 | 3) * depth + varint(203 << 3 | 4) * depth
    raise ValueError(f"unknown generated case {name}")


def hex_bytes(path: pathlib.Path) -> bytes:
    digits = "".join(line.split("#", 1)[0] for line in path.read_text(encoding="utf-8").splitlines())
    return bytes.fromhex("".join(digits.split()))


def encode_text(protoc: str, type_name: str, text: str) -> bytes:
    command = [protoc, *[f"--proto_path={folder}" for folder in PROTO_PATHS], f"--encode={type_name}", *PROTO_FILES]
    result = subprocess.run(command, input=text.encode("utf-8"), capture_output=True)
    if result.returncode != 0:
        raise RuntimeError(f"protoc --encode={type_name} failed: {result.stderr.decode(errors='replace')}")
    return result.stdout


def main() -> None:
    protoc = sys.argv[1] if len(sys.argv) > 1 else str(PROJECT / "build" / "protoc-37.0" / "bin" / "protoc")
    output = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else PROJECT / "build" / "interop" / "reference"
    output.mkdir(parents=True, exist_ok=True)
    rows = []
    for line in (CASES / "manifest.tsv").read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#") or line.startswith("case\t"):
            continue
        case, message, kind, source, written_as, reread = line.split("\t")
        base_kind = kind.removesuffix("-verdict")
        valid = "verdict" if kind.endswith("-verdict") else "yes"
        if base_kind == "json":
            (output / f"{case}.json").write_bytes((CASES / source).read_bytes())
            rows.append((case, message, "json", valid, reread))
            continue
        if base_kind == "text":
            data = encode_text(protoc, written_as if written_as != "-" else message,
                               (CASES / source).read_text(encoding="utf-8"))
        elif base_kind == "hex":
            data = hex_bytes(CASES / source)
        elif base_kind == "gen":
            form, content = generate(source.removeprefix("gen:"))
            data = encode_text(protoc, message, content) if form == "text" else content
        else:
            raise ValueError(f"unknown kind {kind} of case {case}")
        (output / f"{case}.binpb").write_bytes(data)
        rows.append((case, message, "binpb", valid, reread))
    with open(output / "manifest.tsv", "w", encoding="utf-8") as manifest:
        manifest.write("case\tmessage\tformat\tvalid\treread\n")
        for row in rows:
            manifest.write("\t".join(row) + "\n")
    print(f"wrote {len(rows)} reference inputs to {output}")


if __name__ == "__main__":
    main()
