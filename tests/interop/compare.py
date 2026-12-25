"""Compare what a language read from MATLAB's files with what it read from the reference.

    python3 compare.py LANGUAGE [INTEROP_BUILD_FOLDER] [PROTOC]

The program of LANGUAGE wrote, with its own library (see README.md):

    out/<language>/<case>.binpb           the reference input, read and written again
    out/<language>/<case>.reread.binpb    that, read once more as the reread type
    from-matlab/<language>/<case>.binpb         MATLAB's binary file, read and written again
    from-matlab/<language>/<case>.reread.binpb  MATLAB's binary file, read as the reread type
    from-matlab/<language>/<case>.json.binpb    MATLAB's JSON file, read and written as binary
    ... and <name>.error where the library could not read a file.

Both sides are turned into text by protoc --decode, so that the comparison does
not depend on details of an encoding that do not change the content: the order
of map entries and of fields, and the place of unknown fields, which the
specification does not fix. Unknown fields keep their order among themselves
per field number. For JSON, unknown fields and extensions are left out on both
sides, because JSON of MATLAB cannot carry them.

With the LANGUAGE "protoc", the reference input itself is the expected side and
MATLAB's files are only decoded, which makes protoc an independent referee.

The result is build/interop/results/matlab-<language>.tsv with the columns
language, direction, format, case, status, detail.

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
"""

import pathlib
import re
import subprocess
import sys

INTEROP = pathlib.Path(__file__).resolve().parent
PROJECT = INTEROP.parent.parent
PROTO_PATHS = [PROJECT / "tests" / "protos", INTEROP / "protos"]
PROTO_FILES = ["alltypes.proto", "legacy.proto", "modern.proto", "wellknown.proto", "maps.proto",
               "presence.proto", "edges.proto", "jsonnames.proto"]
BLOCK = re.compile(r"^(\S+) \{$")


class Decoder:
    def __init__(self, protoc):
        self.protoc = protoc
        self.cache = {}

    def text(self, data, type_name):
        key = (data, type_name)
        if key not in self.cache:
            command = [self.protoc, *[f"--proto_path={p}" for p in PROTO_PATHS], f"--decode={type_name}",
                       *PROTO_FILES]
            result = subprocess.run(command, input=data, capture_output=True)
            if result.returncode != 0:
                self.cache[key] = (None, result.stderr.decode(errors="replace").strip())
            else:
                self.cache[key] = (result.stdout.decode("utf-8", errors="replace"), "")
        return self.cache[key]

    def reencoded(self, data, type_name):
        """DATA as protoc writes it after reading it: duplicates resolved, parts merged."""
        text, error = self.text(data, type_name)
        if text is None:
            return data
        command = [self.protoc, *[f"--proto_path={p}" for p in PROTO_PATHS], f"--encode={type_name}", *PROTO_FILES]
        result = subprocess.run(command, input=text.encode("utf-8"), capture_output=True)
        return result.stdout if result.returncode == 0 else data


def parse_text(text):
    """Text format of protoc as nested list of (name, value or children)."""
    root = []
    stack = [root]
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line == "}":
            stack.pop()
            continue
        match = BLOCK.match(line)
        if match:
            children = []
            stack[-1].append((match.group(1), children))
            stack.append(children)
        else:
            name, _, value = line.partition(": ")
            stack[-1].append((name, value))
    return root


def normalize(entries, is_dropping_unknown):
    """Unknown fields sorted by number after the known ones; optionally dropped with extensions."""
    known, unknown = [], []
    for name, value in entries:
        if isinstance(value, list):
            value = normalize(value, is_dropping_unknown)
        if name.isdigit():
            if not is_dropping_unknown:
                unknown.append((name, value))
        elif name.startswith("["):
            if not is_dropping_unknown:
                known.append((name, value))
        else:
            known.append((name, value))
    unknown.sort(key=lambda entry: int(entry[0]))
    return known + unknown


def flatten(entries, path=""):
    lines = []
    for name, value in entries:
        if isinstance(value, list):
            lines.append(f"{path}{name} {{")
            lines.extend(flatten(value, f"{path}{name}."))
            lines.append(f"{path}{name} }}")
        else:
            lines.append(f"{path}{name}: {value}")
    return lines


def difference(expected, actual):
    for index, (left, right) in enumerate(zip(expected, actual)):
        if left != right:
            return f"{left[:150]} | vs | {right[:150]}"
    if len(expected) != len(actual):
        longer = expected if len(expected) > len(actual) else actual
        side = "only expected" if len(expected) > len(actual) else "only actual"
        return f"{side} has {longer[min(len(expected), len(actual))][:150]}"
    return ""


def read_cases(reference):
    rows = (reference / "manifest.tsv").read_text(encoding="utf-8").splitlines()[1:]
    return [dict(zip(["name", "message", "format", "valid", "reread"], row.split("\t"))) for row in rows if row]


def main():
    language = sys.argv[1]
    build = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else PROJECT / "build" / "interop"
    protoc = sys.argv[3] if len(sys.argv) > 3 else str(PROJECT / "build" / "protoc-37.0" / "bin" / "protoc")
    decoder = Decoder(protoc)
    reference = build / "reference"
    matlab = build / "out" / "matlab"
    own = build / "out" / language
    seen = build / "from-matlab" / language
    if language == "protoc":
        own, seen = reference, matlab
    lines = []

    def line(form, case, status, detail=""):
        lines.append("\t".join([language, "matlab->" + language, form, case, status, " ".join(detail.split())]))

    def compare(form, case, expected_file, actual_file, type_name, is_dropping_unknown):
        if actual_file.with_name(actual_file.name.removesuffix(".binpb") + ".error").exists():
            error = actual_file.with_name(actual_file.name.removesuffix(".binpb") + ".error").read_text(errors="replace")
            line(form, case, "FAIL", f"{language} rejects it: {error}")
            return
        if not actual_file.exists():
            line(form, case, "SKIP", f"{language} wrote nothing")
            return
        expected_bytes = expected_file.read_bytes()
        if language == "protoc":
            expected_bytes = decoder.reencoded(expected_bytes, type_name)
        expected_text, error = decoder.text(expected_bytes, type_name)
        if expected_text is None:
            line(form, case, "ERROR", f"protoc cannot decode the expected side: {error}")
            return
        actual_text, error = decoder.text(actual_file.read_bytes(), type_name)
        if actual_text is None:
            line(form, case, "FAIL", f"protoc cannot decode what {language} read: {error}")
            return
        expected_lines = flatten(normalize(parse_text(expected_text), is_dropping_unknown))
        actual_lines = flatten(normalize(parse_text(actual_text), is_dropping_unknown))
        detail = difference(expected_lines, actual_lines)
        line(form, case, "FAIL" if detail else "PASS", detail)

    for case in read_cases(reference):
        if case["valid"] != "yes":
            continue
        name = case["name"]
        if (matlab / f"{name}.error").exists():
            line("all", name, "SKIP", "matlab cannot read the reference")
            continue
        # A message that MATLAB read but cannot write is a failure of MATLAB. It
        # then wrote no file of the case at all, see interop.writeFiles.
        unwritten = [form for form in ("binpb", "json") if (matlab / f"{name}.{form}.error").exists()]
        for form in unwritten:
            error = (matlab / f"{name}.{form}.error").read_text(errors="replace")
            line(form, name, "FAIL", f"matlab cannot write it: {error}")
        if unwritten:
            continue
        if language != "protoc" and (own / f"{name}.error").exists():
            error = (own / f"{name}.error").read_text(errors="replace")
            line("all", name, "SKIP", f"{language} cannot read the reference: {error}")
            continue
        if language == "protoc":
            # protoc reads no JSON, so it only checks MATLAB's binary files.
            if case["format"] == "binpb":
                compare("binpb", name, reference / f"{name}.binpb", matlab / f"{name}.binpb", case["message"], False)
            continue
        expected = own / f"{name}.binpb"
        compare("binpb", name, expected, seen / f"{name}.binpb", case["message"], False)
        if case["reread"] != "-" and case["format"] == "binpb":
            compare("binpb-reread", name, own / f"{name}.reread.binpb", seen / f"{name}.reread.binpb",
                    case["reread"], False)
        if (own / f"{name}.json").exists() or (seen / f"{name}.json.binpb").exists() \
                or (seen / f"{name}.json.error").exists():
            compare("json", name, expected, seen / f"{name}.json.binpb", case["message"], True)
    results = build / "results"
    results.mkdir(parents=True, exist_ok=True)
    (results / f"matlab-{language}.tsv").write_text("\n".join(lines) + "\n", encoding="utf-8")
    statuses = [row.split("\t")[4] for row in lines]
    print(f"{language}: " + ", ".join(f"{statuses.count(s)} {s}" for s in sorted(set(statuses))))


if __name__ == "__main__":
    main()
