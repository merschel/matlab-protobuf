# Conformance tests

The protobuf project ships a test program that every implementation is measured with: the
conformance test runner. It sends messages in the binary encoding and in JSON, valid and
invalid ones, and checks what comes back. These tests run matlab-protobuf against it. They are
not part of `buildtool`, because the runner must be built from the C++ sources of protobuf and
does not run on Windows. `run.sh` runs them, and so does the job `conformance tests` of the CI
on Linux, which shows the result in the summary of its run.

## Result

With `protoc` and the sources of protobuf 36.2, on 2026-12-03:

| Tests | Number |
|---|---:|
| Binary encoding and JSON | 5649 |
| passed | 5642 |
| failed, all listed in `failure_list.txt` | 3 |
| skipped (test messages of the edition `UNSTABLE`) | 4 |
| Text format, skipped: matlab-protobuf has none | 909 |

No test ended in an error of MATLAB itself. The 3 failures have one cause, which the main README
lists under "Not supported": extensions are kept as unknown fields, so JSON knows no extension
by its name, and the text of an extension is not checked for valid UTF-8. All three are
recommended tests, no required ones.

The first run had 47 failures. The other 44 are fixed:

| Cause | Tests |
|---|---:|
| A message field that arrives in several parts was not merged | 20 |
| JSON: a number beyond the range of `double` was read as infinity | 8 |
| JSON: half a surrogate pair in a `\u` escape became U+FFFD | 12 |
| Binary: a tag that was padded to more than five bytes was accepted | 4 |

## How it works

The runner starts a test program and talks to it through standard input and output: it writes a
`ConformanceRequest` and reads a `ConformanceResponse`, each preceded by its length. MATLAB
cannot read bytes from its standard input. The requests do not depend on earlier responses,
though, so the tests run in three steps, and MATLAB is started only once:

```
runner ──requests──▶ testee.py record ──▶ requests.bin
                                              │
                          MATLAB: conformancetest.respond
                                              │
runner ◀─responses── testee.py replay ◀── responses.bin
```

1. **Record.** The runner runs with `testee.py record`, which stores every request and answers
   "skipped".
2. **MATLAB.** `conformancetest.generateClasses` writes the classes for `conformance.proto` and
   for the test messages of proto2, proto3 and edition 2023. `conformancetest.respond` then reads every
   request with the generated `ConformanceRequest`, decodes the message it holds, encodes it
   in the format that is asked for and writes a `ConformanceResponse`. An input that the
   runtime rejects becomes a `parse_error`, any other error a `runtime_error`.
3. **Replay.** The runner runs again, with `testee.py replay`. It sends the same requests, and
   every one gets the response that MATLAB gave to the same bytes. Now the runner judges them.

## Running the tests

```
tests/conformance/run.sh all
```

or step by step: `runner`, `record`, `matlab`, `replay`. Needed are `cmake`, a C++ compiler,
`python3`, `matlab` on the path, and the `protoc` of the tests in `build/protoc-<version>`
(or `PROTOC`). The first step downloads the sources of protobuf, abseil and jsoncpp from GitHub,
checks them against `sources-sha256.txt` and builds the runner, which takes a few minutes.
Everything is written below `build/conformance`.

Without `matlab` on the path, run the step `matlab` in an open MATLAB, from the project folder:

```matlab
addpath("toolbox", "tests/conformance/matlab");
addpath(conformancetest.generateClasses());
conformancetest.respond("build/conformance/requests.bin", "build/conformance/responses.bin")
```

The CI keeps the built runner and the sources in a cache, whose key changes with
`sources-sha256.txt` and `run.sh`.

The runner prints one line per suite, e.g.

```
CONFORMANCE SUITE PASSED: 5642 successes, 4 skipped, 3 expected failures, 0 unexpected failures.
```

and fails if a test fails that `failure_list.txt` does not name. It also fails if a test of the
list passes: remove the line then. `build/conformance/results/failing_tests.txt` holds the new
failures in the form of the list.

## After a new version of protobuf

The version of the sources follows `tests/reference/descriptor-protoc.txt`. After changing it,
add the checksums of the three archives to `sources-sha256.txt`; `run.sh runner` names the
archive whose checksum is missing.

## Files

| File | Purpose |
|---|---|
| `run.sh` | builds the runner and runs the steps |
| `testee.py` | the program that the runner starts: records requests, replays responses |
| `matlab/+conformancetest/generateClasses.m` | generates the classes for the messages of the tests |
| `matlab/+conformancetest/respond.m` | answers the recorded requests with the generated classes |
| `matlab/+conformancetest/readMessages.m` | reads a file of messages that are preceded by their length |
| `failure_list.txt` | the tests that are known to fail, with their cause |
| `sources-sha256.txt` | checksums of the source archives that may be unpacked |
