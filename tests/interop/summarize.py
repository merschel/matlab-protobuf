"""Summarize the results of the interop tests as Markdown tables.

    python3 summarize.py [INTEROP_BUILD_FOLDER]

Reads build/interop/results/*.tsv, written by compare.py (matlab-<language>.tsv,
MATLAB writes and the language reads) and by interop.checkLanguage
(<language>-matlab.tsv, the language writes and MATLAB reads), and prints:

1. per language and direction, the number of PASS, FAIL, SKIP and ERROR,
   separately for the binary format and JSON;
2. every FAIL and ERROR with its detail;
3. the acceptance (A) or rejection (r) of every input that may be invalid,
   for MATLAB and every language, with the cases where MATLAB stands alone.

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
"""

import collections
import pathlib
import sys

PROJECT = pathlib.Path(__file__).resolve().parent.parent.parent
ORDER = ["python", "typescript", "javascript", "java", "kotlin", "cpp", "swift", "julia", "go", "rust", "csharp",
         "php", "protoc"]


def rows(path):
    for line in path.read_text(encoding="utf-8").splitlines():
        if line:
            yield line.split("\t")


def main():
    build = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else PROJECT / "build" / "interop"
    results = build / "results"
    counts = collections.OrderedDict()
    failures = []
    verdicts = collections.OrderedDict()
    for language in ORDER:
        for name, direction in ((f"matlab-{language}.tsv", f"MATLAB → {language}"),
                                (f"{language}-matlab.tsv", f"{language} → MATLAB")):
            path = results / name
            if not path.exists():
                continue
            for language_name, _, form, case, status, detail in rows(path):
                if form == "verdict":
                    verdict = detail.split(";")[0].split("=", 1)[1].split()[0] if status != "SKIP" else "-"
                    entry = verdicts.setdefault(case, {})
                    entry[language] = verdict
                    if "matlab=" in detail:
                        entry["matlab"] = detail.split("matlab=")[1].split()[0]
                    continue
                kind = "JSON" if form == "json" else "binary"
                key = (direction, kind)
                counts.setdefault(key, collections.Counter())[status] += 1
                if status in ("FAIL", "ERROR"):
                    failures.append((direction, form, case, status, detail))

    print("| Direction | Format | PASS | FAIL | SKIP | ERROR |")
    print("|---|---|---:|---:|---:|---:|")
    for (direction, kind), counter in counts.items():
        print(f"| {direction} | {kind} | {counter['PASS']} | {counter['FAIL']} | {counter['SKIP']} | {counter['ERROR']} |")

    print("\n| Direction | Format | Case | Status | Detail |")
    print("|---|---|---|---|---|")
    for direction, form, case, status, detail in failures:
        print(f"| {direction} | {form} | `{case}` | {status} | {detail[:160].replace('|', '/')} |")

    languages = [language for language in ORDER if any(language in entry for entry in verdicts.values())]
    print("\n| Case | MATLAB | " + " | ".join(languages) + " | MATLAB alone |")
    print("|---|:-:|" + ":-:|" * len(languages) + ":-:|")
    short = {"accept": "A", "reject": "r", "-": "–"}
    for case, entry in verdicts.items():
        matlab = short.get(entry.get("matlab", "-"), "?")
        marks = [short.get(entry.get(language, "-"), "?") for language in languages]
        others = [mark for mark in marks if mark != "–"]
        alone = "**yes**" if others and all(mark != matlab for mark in others) else ""
        print(f"| `{case}` | {matlab} | " + " | ".join(marks) + f" | {alone} |")


if __name__ == "__main__":
    main()
