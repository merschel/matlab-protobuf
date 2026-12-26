# matlab-protobuf

Protocol Buffers for MATLAB: a code generator (`protogen.generate`) that turns `.proto` files into
plain MATLAB code, and the runtime that this code calls. The generated code must run with base
MATLAB only: no Java, no Python, no MEX, no toolboxes. Target release is R2022b or newer.

README.md describes the user-facing behaviour. This file is about working on the code.

## Commands

Run from the project root in MATLAB.

| Task | Command |
|---|---|
| Code Analyzer and all tests | `buildtool` |
| Only the tests | `buildtool test` |
| Tests with statement coverage | `buildtool coverage` (writes `build/coverage/summary.md`) |
| Running times of the performance tests | `buildtool benchmark` (writes `build/benchmark/summary.md`) |
| Toolbox file of the current version | `buildtool package` (writes `build/release/*.mltbx`) |
| One test class | `runtests("tests/GeneratorTest.m")` |
| Create the descriptor classes again | see "Descriptor classes" below |
| Create the reference files again | `python tests/tools/make_reference.py` (see below) |

The tests add `toolbox` to the path with a `PathFixture`. Do not call `addpath` in code or tests;
the Code Analyzer configuration in `resources/` rejects it.

## Layout

```
toolbox/+protogen/
  generate.m          public entry point
  version.m           the one place that names the version
  plugin.m            answers the request of protoc when it runs the generator as a plugin
  +internal/          generator: descriptor model, feature resolution, code emitters
  +runtime/           functions that generated code calls; copied into every output
  +descriptor/        GENERATED from google/protobuf/descriptor.proto, do not edit; nested
                      types are in subfolders, e.g. +DescriptorProto/ExtensionRange.m
toolbox/bin/          protoc-gen-matlab (sh) and protoc-gen-matlab.cmd: what protoc starts
tests/
  GeneratorTest.m     generates code for tests/protos and compares with tests/reference
  PerformanceTest.m   running times of the code that handles many values at once
  RuntimeTest.m       runtime functions against the encoding guide
  ReleaseTest.m       version and changelog fit together
  +fuzz/              random inputs and random messages for the fuzzing in GeneratorTest
  protos/             test schemas and one *.textproto message per reference file
  reference/          binary and JSON files written by the Python library, committed
  tools/make_reference.py
  tools/fetch.sh      downloads an archive and checks its checksum, for the scripts here and the CI
  interop/            optional tests against the protobuf libraries of twelve languages
  conformance/        run of the conformance test runner of protobuf, a job of its own in the CI
  schemas/            optional run of the generator over public collections of proto files
resources/codeAnalyzerConfiguration.json   style rules that the Code Analyzer checks
.github/workflows/ci.yml                   buildtool on three systems, tests with R2022b, conformance tests
.github/workflows/fuzzing.yml              long fuzzing with a new seed, every week
.github/workflows/release.yml              a tag <version> builds the toolbox file and publishes the release
.github/download-protoc.sh                 puts the protoc of the tests into build/ on a runner
.github/protoc-sha256.txt                  checksums of the protoc archives that may be unpacked
.github/use-license-token.sh               passes a batch licensing token on to the later steps
.github/dependabot.yml                     proposes newer commits of the actions
.github/codecov.yml                        Codecov only informs, it fails no check
CHANGELOG.md          what every version brought; the release takes its notes from it
CITATION.cff          how to cite the toolbox; GitHub shows it as "Cite this repository"
THIRD_PARTY_NOTICES.txt   copyright and license of Google for the descriptor classes
CONTRIBUTING.md       how to report bugs and propose changes
SECURITY.md           how to report a vulnerability
build/                not committed; may hold build/protoc-<version>/bin/protoc
```

## How the generator works

1. `generate` lets `protoc` write a descriptor set (`--include_imports --descriptor_set_out`).
   `protoc` does all parsing and name resolution; there is no proto parser here.
2. `readDescriptorSet` decodes it with the classes in `protogen.descriptor`. If they are missing,
   `bootstrapDescriptorSet` takes over, a reader written by hand that knows just enough to
   generate them and is accepted for `descriptor.proto` only.
3. `collectTypes` flattens messages, enums and services into one list with their MATLAB names.
   A nested type keeps its name: `Outer.Inner` becomes the class `Inner` in the namespace
   `pkg.Outer`, i.e. `+pkg/+Outer/Inner.m` next to `+pkg/Outer.m`. MATLAB allows a namespace
   that is named like a class (checked with R2022b and the latest release on all systems of
   the CI). `validateNames` then rejects names that MATLAB or the file system cannot hold,
   before anything is written, among them a nested type that is named like a static method of
   its enclosing class: MATLAB would find the type instead of the method. A type must not be
   named like a static method of its own class either, because MATLAB would take the method for
   the constructor, nor like one of the names that MATLAB reserves in a `classdef`, e.g. `events`.
   A new static method of generated classes must be added to the list in `validateNames`. This
   naming is part of the interface of generated code and must not change.
4. `describeFields` turns each field into the facts the emitters need (presence, packing, group
   encoding, closed enum, map, tags, default expression).
5. `emitMessage`, `emitEnum`, `emitService` and `emitRegistry` return source lines as string
   columns. `generate` writes them and copies the runtime.

**Plugin.** `protoc --matlab_out=...` starts `toolbox/bin/protoc-gen-matlab`. The script stores
the `CodeGeneratorRequest` from standard input in a file, starts `matlab -batch` with
`protogen.plugin` and prints the `CodeGeneratorResponse` that it wrote. `plugin` turns the request
into a descriptor set (the proto files are field 15 instead of field 1), calls `generate` into a
temporary folder and packs the written files. Request and response are read and written with the
runtime functions; there are no generated classes for `plugin.proto`. The `maximum_edition` of the response is
the newest of `supportedEditions`. Keep both scripts in step; the Windows one has not been run
yet. Called with `matlab-batch` in `PROTOGEN_MATLAB`, the scripts leave out `-batch`. The plugin
is experimental: README.md excludes it from what a major version keeps stable, until the scripts
run in the CI on all three systems.

**Features.** The generator thinks in the features of editions (`fileFeatures`,
`resolveFeatures`). proto2 and proto3 are fixed feature sets; `required`, `group`, `[packed]`
and proto3 `optional` are mapped in `describeFields`. Only the six features that affect the
encoding matter. Editions 2023 (1000), 2024 (1001) and 2026 (1002) share their defaults. A new
edition is added in `supportedEditions` after checking its `edition_defaults` in
`descriptor.proto`; if they differ, `fileFeatures` needs them.

**Runtime copy.** `copyRuntime` copies `+runtime` into the output and replaces the text
`protogen.runtime` by the target namespace. Runtime files must therefore refer to each other
only as `protogen.runtime.<name>` (in `import` lines), never by another spelling.
`typeRegistry.m` is a template that `emitRegistry` overwrites in the output.

**Generated code.** A message is a struct; its class has static methods `new`, `decode`,
`encode`, `toJson`, `fromJson`, `get`, `withDefaults`, `schema`. `decode` calls `splitFields` once and then selects the
occurrences of each field by number and wire type together (`tagValues == T`) instead of looping
over the wire, so repeated fields are decoded in one vectorized call. An occurrence with another
wire type is an unknown field. Embedded messages are decoded with `decode(bytes, nLevels + 1)`;
beyond 100 levels `decode` throws, like `splitFields` for groups. The occurrences of a singular
message field are parts of one message: `decode` gets their bytes one after the other
(`gatherBytes`), which merges them; in a oneof only the parts since another member count. Before
the last occurrence of a singular closed enum or of its oneof is selected, the occurrences with
numbers that the enum does not name go to the unknown fields and their `tagValues` become 0, so
that they neither replace a value nor get lost (`unnamedNumberFilter`). Unset fields with presence are `[]`. Every message has the
field `unknownFields` (raw bytes) that `encode` writes back. Maps are `dictionary`.
`describeFields` turns the default of the schema into the expression `schemaDefault`, which
`schema()` holds as `defaultValue`; `get` (`fieldValue` of the runtime) returns it for one field
that is `[]`, and `withDefaults` (`fillDefaults`) puts it into all scalar fields that are `[]`. This form of a message is final: a new feature must not change
what a field holds, only add to it.

A package may be named like a variable or an imported function of `decode` and `encode`, e.g.
`items`. MATLAB would then take `items.Item.decode(...)` for a use of the variable, so `methodCall`
in `emitMessage` writes `feval("items.Item.decode", ...)` for these names. A new variable in the
code of these two methods must be added to the list there. The class then also holds a line
`%#function items.Item` for every class that it calls this way, else
`matlab.codetools.requiredFilesAndProducts` would not find them.

A schema may hold any text (`json_name`, default values, file names). The emitters write such
text only through `textLiteral` (string literal) or `commentText` (comment), never with
`"""" + text + """"`, else a quote or a line break in the schema becomes code.

**JSON.** The functions come in pairs for the two directions: `...Text` writes JSON,
`...Value` reads it (`jsonScalarText`/`jsonScalarValue`, `jsonMessageText`/`jsonMessageValue`,
`jsonWellKnownText`/`jsonWellKnownValue`). `jsonParse` returns a tree: objects are structs with `keys` and `values`, strings are
string scalars, numbers are char rows with the original text, arrays are cells. Arrays of only
numbers or only plain strings stay one text (`numbers`, `texts`) so that millions of values are
converted in one call; `jsonElements` expands them. `jsondecode` is not used, because it renames
keys and rounds 64-bit integers. The JSON methods are driven by `schema()`, not by generated code.
An enum class has the method `jsonNames` with the names that the schema sets for JSON
(`(pb.enumvalue.json).string`, edition 2026). Only the JSON functions use them, through
`enumJsonNames`; `toName` and `fromName` know the declared names only.

## Workflows

**After changing an emitter or the runtime**, create the descriptor classes again, because they
are generated code and a test compares them:

```matlab
protogen.generate("google/protobuf/descriptor.proto", OutputFolder="toolbox", ...
    Namespace="protogen.descriptor", RuntimeNamespace="protogen.runtime", ...
    Protoc=fullfile(pwd, "build", "protoc-37.0", "bin", "protoc"));
```

Use the `protoc` version named in `tests/reference/descriptor-protoc.txt`, or update that file.
The generator does not remove files. If a type of `descriptor.proto` was renamed or removed,
delete the folder `+descriptor` first; the bootstrap reader then takes over for this one run.

**After changing a file in `tests/protos`**, run `tests/tools/make_reference.py` with a Python
that has the `protobuf` package matching the `protoc` version, and commit `tests/reference`.
Set `PROTOC` if the right `protoc` is not on the path. Map entries may change their order between
library versions; that is not an error.

**CI.** The MATLAB actions license only the MATLAB that they start themselves. The second MATLAB
of `protocRunsPlugin` therefore needs a batch licensing token in the secret `MLM_LICENSE_TOKEN`;
without it the test is skipped, and the scripts in `toolbox/bin` are not run by the CI at all.
The runners download the `protoc` named in `tests/reference/descriptor-protoc.txt`, so
changing that file also changes the version in the CI; the checksums of the new archives then
belong into `.github/protoc-sha256.txt`, else the download is rejected. The workflow names the
actions by commit; `.github/dependabot.yml` proposes newer ones. The tests must keep running with R2022b:
no test fixtures or functions that are newer.

**Compatibility.** Since version 1.0, README.md promises under "Compatibility" what code of
users can rely on within a major version: the names of generated classes, the form of a message,
the static methods of generated classes, `protogen.generate` with its options, the identifiers
of errors and R2022b as oldest release. Read that section before changing an emitter,
`collectTypes`, `validateNames`, `describeFields` or an error identifier. A change may add to
the interface; it must not alter or remove what is there. Whatever breaks that promise needs a
new major version and the consent of the maintainer.

**Releases.** The version is the text in `toolbox/+protogen/version.m`, nowhere else. To release:
set the version there, describe it under a heading `## <version>` at the top of `CHANGELOG.md`
(`ReleaseTest` checks that the two fit), merge, then tag the commit of `main` with the version,
e.g. `1.0.0` without a leading `v`, and push the tag. `.github/workflows/release.yml` checks
tag, version and changelog, runs `buildtool check test package` and creates the release of
GitHub with the toolbox file and the notes from the changelog. File Exchange is connected to the
repository through GitHub Releases and takes every release from there: it offers the attached
toolbox file and wants the release to carry the version of that file. Its page shows the summary
and the description of that file. Tags that were added on the page were gone after every release
whose file named none, so `buildfile.m` sets the tags of the file (`Tags`, since R2026b); change
them there, not on the page. `CITATION.cff` names no
version, so that it needs no change for a release. `buildtool package` builds the file from a
copy of `toolbox` plus `LICENSE` and `THIRD_PARTY_NOTICES.txt`; the identifier in `buildfile.m`
names the toolbox for the Add-On Manager and must never change. A patch version fixes, a minor
version adds, a major version may break.

**Coverage.** `buildtool coverage` runs the tests and reports the share of the statements of
generator and runtime that ran; the Linux job of the CI shows the text in the summary of its run.
Generated code calls a copy of the runtime in its own namespace, so the coverage plugin alone
reports most of the runtime as untested. The task therefore adds the lines that the profiler saw
running in the copies; `CodeCoveragePlugin` or `addCodeCoverage` without that step show a
coverage that is far too low. The descriptor classes are generated code and are not counted.
The task also writes `build/coverage/codecov.json`, the same result by line, which the Linux job
passes on to Codecov for the badge in README.md.

**Fuzzing.** Two tests of `GeneratorTest` work with random input from a fixed seed.
`mutatedInputIsReadOrRejected` changes the reference messages at random places, as bytes and as
JSON: whatever arrives must be read or rejected with an error of the runtime, never with another
MATLAB error. `randomMessagesSurviveRoundTrip` fills messages with values at the limits of their
types, which must pass the binary encoding and JSON unchanged. Every build runs a few hundred
inputs; for a long run, e.g. after a change of the wire format or of JSON, set the number of
inputs per test: `setenv("PROTOGEN_FUZZ_ROUNDS", "400")`, which takes about three minutes.
`PROTOGEN_FUZZ_SEED` sets another seed. A failure names its seed and its round, so the same run
finds it again. `.github/workflows/fuzzing.yml` runs the two tests every week with 2000 inputs per
test and the number of the run as seed; its summary shows the commands that repeat the run. After
a fix, add a test with the input that failed, because the next run has another seed.

**Interop tests.** `tests/interop` exchanges messages between MATLAB and the protobuf libraries
of Python, TypeScript, JavaScript, Java, Kotlin, C++, Swift, Julia, Go, Rust, C# and PHP, in
both directions, binary and JSON, with 111 cases that include many edge cases and invalid
inputs. The tests are optional: neither `buildtool` nor the CI runs them, because they need all
twelve toolchains. Run them with `tests/interop/run.sh all` after a change of the wire format,
of JSON or of `describeFields`, and compare the result tables of `tests/interop/summarize.py`
with the previous run; `tests/interop/README.md` explains the procedure. The MATLAB part
(`tests/interop/matlab/+interop`) follows the style rules of this file like any other code. A
new case goes into `tests/interop/cases/manifest.tsv`; the test classes do not use them.

**Performance.** `tests/PerformanceTest.m` guards the vectorized code: repeated numeric fields
and JSON lists of numbers are handled without a loop over the values. It runs with the other
tests and compares only times of one run, so that the machine does not matter: the time must
grow as the input does, and a value among many must be handled at least four times faster than
the runtime handles one alone. If one of its tests fails after a change, a loop over the values
or a search per element came in. `buildtool benchmark` runs the class as performance test and
reports the times in milliseconds; compare them before and after a change on the same machine.

**Conformance tests.** `tests/conformance/run.sh all` builds the conformance test runner from
the sources of protobuf and lets it judge MATLAB: 5822 tests of the binary encoding and of JSON.
`buildtool` does not run them, because the runner is C++, takes minutes to build and needs
`fork`; the CI runs them in a job of its own on Linux and keeps the built runner in a cache.
MATLAB cannot read its standard input, so the requests of the runner are recorded, answered by
`conformancetest.respond` in one MATLAB and replayed; `tests/conformance/README.md` explains the
steps. `failure_list.txt` names the tests that are known to fail. The runner reports every other
failure, and also a test of the list that passes: remove its line after a fix. The job calls
the same MATLAB functions as the step `matlab` of `run.sh`; keep the two in step. The badge in
README.md names the number of passed tests as fixed text: change it together with the table in
`tests/conformance/README.md`.

**Public schemas.** `tests/schemas/run.sh all` downloads the proto files that ship with protobuf,
those of OpenTelemetry and a part of googleapis, about 220 files, and lets the generator
translate them; the Code Analyzer then checks the generated code, and every class is tried once.
Neither `buildtool` nor the CI runs this. Run it after a change of `collectTypes`,
`validateNames`, `describeFields` or an emitter; `tests/schemas/README.md` has the last result.
Two files are rejected, because they have no package. Before R2025a, a third one is: it has a field
name of 110 characters, and MATLAB allowed 63.

**protoc versions.** Edition 2024 needs `protoc` 32, edition 2026 needs 36. The tests prefer
`build/protoc-*/bin/protoc` and skip, with a message, what the `protoc` they find is too old for.

## Style

The machine-checkable rules are in `resources/codeAnalyzerConfiguration.json`; `buildtool check`
must report nothing, also for generated code (`generatedCodeHasNoCodeIssues`). Beyond that:

- Indent the whole content of every function by one level: help text, `arguments`, code. This
  also holds for function files and for code that the generator writes.
- Every function that takes inputs has an `arguments` block. No empty `arguments` blocks.
  Nested functions cannot have one (MATLAB rejects it).
- Inside a namespace, call other functions through specific imports
  (`import protogen.runtime.readScalar`), no wildcard imports. Tests call fully qualified names.
- `string` and double quotes; `char` only where text is cut at positions or is large (the JSON
  parser), with a comment saying so.
- Names: lowerCamelCase; `n...` for counts, `idx...` for indices, `is`/`has...` for logicals; no
  `i`/`j`; no variable named like a built-in (`input`, `values`, `keys`, `count`, ...). The list that
  the build checks is `NoShadowedBuiltins` in the Code Analyzer configuration; terms of the
  subject such as `type`, `text` or `seconds` are deliberately not on it.
- Errors carry three-part identifiers: `protobuf:wire:malformed`, `protobuf:message:...`,
  `protobuf:json:...`, `protobuf:enum:...` in the runtime, `protogen:generate:...` and
  `protogen:protoc:...` in the generator. `protobuf:runtime:unknownType` is the one error of the
  runtime that input cannot cause: a field type that does not exist, i.e. a bug in the caller.
  One identifier stands for one cause.
- H1 line `%NAME  Summary.`, comments in English, no commented-out code. Every source file
  carries `% Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause`.
- Preallocate; collect pieces in a cell and concatenate once instead of growing arrays in loops.
- Tests are `matlab.unittest.TestCase` classes. `TestParameter` properties are UpperCamelCase, so
  the method argument of the same name needs
  `%#ok<naming.variable.casing> must match the name of the TestParameter property`.

## Pitfalls that already cost time

- `struct("field", value)` creates a struct *array* if `value` is a cell or struct array. Assign
  fields one by one, or wrap the value in `{}`.
- `repelem(x, n)` returns a row for scalar `x`; use `repelem(x, n, 1)` for a column.
- Integer arithmetic saturates instead of overflowing. Never rely on wrap-around; `bitshift`
  drops bits, `cast` saturates.
- `typecast` needs a vector and fails on some empties; see `reinterpret` in `decodeValues`.
- A file that imports a function which does not exist yet does not parse. Tests therefore call
  generated code with qualified names, never through `import`.
- `Edition` and other descriptor enums are closed (proto2). A number that the committed
  descriptor classes do not name lands in `unknownFields`, see `editionOfUnknownFields`.
- Key and value of a map entry are always written, even at their default value; other
  implementations do the same and byte comparisons depend on it.
- `join` of an empty string array is not `""`; build padding with `repmat` of chars.
- Regular expressions live in MATLAB strings unescaped: write `"\s"`, not `"\\s"`.
- `\d` matches the digits of every script, e.g. Arabic or full-width ones, and `double` reads
  them. Input is checked with `[0-9]`.
- Names of files and folders reach a command line of `system` only through `shellQuote`. In
  double quotes, a shell of Unix still replaces `$NAME` and `$(command)`. That does not keep the
  called program from taking a name for an argument: `protoc` reads its arguments from a file for
  a name like `@args.proto`, and they can start a program. `runProtoc` therefore puts `./` in
  front of names that begin with `@` or `-`.
- `decode` limits the nesting within one message only. The bytes of an `Any` are decoded by
  `toJson`, which has a limit of its own.

- The start script of MATLAB sets the environment variable `MATLAB_COMMAND`, and a process that
  MATLAB starts on Linux inherits it. Do not use that name for anything else.

## Not supported (do not assume it works)

gRPC or any transport, access to proto2 extensions by name, custom options (except the JSON
name of enum values of edition 2026, see `jsonNamesOf`), keeping invalid UTF-8 of proto2
`string` fields (it becomes U+FFFD; proto3 and editions reject it, see `readText`).

README.md lists what a user may run into under "Known issues": extensions, and the plugin
scripts in `toolbox/bin`, which the CI does not run and of which the Windows one has never run.
Add a point there when something is found that is not fixed.
