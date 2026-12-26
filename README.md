# Protocol Buffers for MATLAB

[![CI](https://github.com/merschel/matlab-protobuf/actions/workflows/ci.yml/badge.svg)](https://github.com/merschel/matlab-protobuf/actions/workflows/ci.yml)
[![Fuzzing](https://github.com/merschel/matlab-protobuf/actions/workflows/fuzzing.yml/badge.svg)](https://github.com/merschel/matlab-protobuf/actions/workflows/fuzzing.yml)
[![Conformance tests of protobuf: 5815 of 5822 pass](https://img.shields.io/badge/conformance-5815%20of%205822-brightgreen)](tests/conformance/README.md)
[![Coverage](https://codecov.io/gh/merschel/matlab-protobuf/branch/main/graph/badge.svg?precision=1)](https://codecov.io/gh/merschel/matlab-protobuf)
[![View Protocol Buffers for MATLAB on File Exchange](https://www.mathworks.com/matlabcentral/images/matlab-file-exchange.svg)](https://www.mathworks.com/matlabcentral/fileexchange/185379-protocol-buffers-for-matlab)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/18088/badge)](https://www.bestpractices.dev/projects/18088)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25135204.svg)](https://doi.org/10.5281/zenodo.25135204)
[![Latest release](https://img.shields.io/github/v/release/merschel/matlab-protobuf?sort=semver)](https://github.com/merschel/matlab-protobuf/releases/latest)
[![MATLAB R2022b or newer](https://img.shields.io/badge/MATLAB-R2022b%2B-orange)](#requirements)
[![Platforms: Linux, Windows, macOS](https://img.shields.io/badge/platforms-Linux%20%7C%20Windows%20%7C%20macOS-lightgrey)](#requirements)
[![Syntax: proto2, proto3, editions](https://img.shields.io/badge/protobuf-proto2%20%7C%20proto3%20%7C%20editions-blue)](#supported)
[![License: BSD 3-Clause](https://img.shields.io/github/license/merschel/matlab-protobuf)](LICENSE)

Protocol Buffers for MATLAB: a code generator that turns `.proto` files into plain MATLAB code,
and the runtime that this code needs.

The generated code has no dependencies: no Java, no Python, no MEX files and no toolboxes. The
folder that the generator writes can be passed on as is and works wherever MATLAB runs.

Binary encoding and JSON mapping are tested with the conformance tests of protobuf and against
the protobuf libraries of twelve other languages. Since version 1.0, the interface is stable,
see [Compatibility](#compatibility); [CHANGELOG.md](CHANGELOG.md) lists the versions.

## Requirements

- MATLAB R2022b or newer
- [`protoc`](https://protobuf.dev/installation/), the protocol buffer compiler — only for
  generating code, not for using the generated code

## Installation

In MATLAB, open the Add-On Explorer, search for "Protocol Buffers for MATLAB" and install it. The
toolbox comes from [File Exchange](https://www.mathworks.com/matlabcentral/fileexchange/185379-protocol-buffers-for-matlab),
which takes every release of this repository.

Or download the file `protocol-buffers-for-matlab-<version>.mltbx` of the
[latest release](https://github.com/merschel/matlab-protobuf/releases/latest) and open it in
MATLAB, or install it with `matlab.addons.install`. The toolbox then appears in the Add-On
Manager as "Protocol Buffers for MATLAB", and `protogen.version()` returns its version.

Without the file, clone this repository and put its folder `toolbox` on the path:
`addpath("path/to/matlab-protobuf/toolbox")`.

## Usage

```matlab
protogen.generate("person.proto", OutputFolder="generated");
```

For this file

```proto
syntax = "proto3";
package com.example;

message Person {
  string name = 1;
  repeated int32 lucky_numbers = 2;
  optional uint32 age = 3;
  map<string, string> tags = 4;
}
```

the generator writes `generated/+com/+example/Person.m` and the runtime functions in
`generated/+com/+example/+runtime`. Then:

```matlab
addpath("generated")

person = com.example.Person.new();      % struct with all fields at their default value
person.name = "Ada";
person.lucky_numbers = [7 13];
person.tags("role") = "engineer";

bytes = com.example.Person.encode(person);   % uint8 row
person = com.example.Person.decode(bytes);

text = com.example.Person.toJson(person, PrettyPrint=true);
person = com.example.Person.fromJson(text);
```

A message is a struct; its class only holds the functions that create, read and write it. The
help text of every generated class lists the fields with their types (`help com.example.Person`).

| Method | Purpose |
|---|---|
| `new()` | message with all fields at their default value |
| `decode(bytes)` / `encode(message)` | binary encoding |
| `fromJson(text)` / `toJson(message)` | [JSON mapping](https://protobuf.dev/programming-guides/json/) of protocol buffers |
| `get(message, name)` | value of a field, or its default value if the field is not set |
| `withDefaults(message)` | message with the default value in every scalar field that is not set, except members of a `oneof` |
| `schema()` | description of the message and its fields |

Options of `protogen.generate`:

| Option | Meaning |
|---|---|
| `OutputFolder` | folder that receives the namespace folders (default: current folder) |
| `Namespace` | MATLAB namespace that replaces the package of the named files, e.g. `"myapp.pb"`, in every file that has this package; the named files must share one package |
| `RuntimeNamespace` | namespace that receives the runtime functions (default: the namespace of the last named file + `.runtime`) |
| `ProtoPath` | folders in which `protoc` searches for imports |
| `Protoc` | file of `protoc`, or its name on the system path (default: found automatically); an error if it does not run |
| `DescriptorSet` | file written by `protoc --include_imports --descriptor_set_out`, to generate without calling `protoc`; the proto files then name files of the set (default: its last file) |

### As a plugin of `protoc` (experimental)

> **Experimental.** The plugin is not part of what version 1.0 keeps stable: its scripts, its
> options and its behaviour may change in any version. The script for Windows has never been
> run, and the CI does not run the scripts on any system, because they start a second MATLAB,
> which needs a batch licensing token there. On macOS the plugin is tested on a machine with a
> licensed MATLAB. `protogen.generate` is the tested way to generate code.

`protoc` can also call the generator, as it does for other languages:

```sh
export PATH="$PATH:path/to/matlab-protobuf/toolbox/bin"
protoc --matlab_out=generated person.proto
```

Without changing the `PATH`, name the script with
`--plugin=protoc-gen-matlab=path/to/matlab-protobuf/toolbox/bin/protoc-gen-matlab` (on Windows
`protoc-gen-matlab.cmd`).

- The script starts MATLAB for every call of `protoc`, which takes some seconds, so MATLAB and a
  license are needed where the code is generated. It uses the command in the environment variable
  `PROTOGEN_MATLAB`, else `matlab` from the `PATH`, else on macOS the newest MATLAB in
  `/Applications`. In a build pipeline that licenses MATLAB with a batch licensing token, set
  `PROTOGEN_MATLAB=matlab-batch`. The MATLAB actions of GitHub license only the MATLAB that they
  start themselves, so without such a token the plugin does not run there; use a descriptor set
  instead, see below.
- The output is that of `protogen.generate`: the classes of the named files and of the files they
  import, and the runtime functions. Name all proto files of a project in one call of `protoc`,
  because the runtime lists the types of one call. With `buf`, that is `strategy: all`.
- Options follow `--matlab_opt=` or precede the folder, separated by commas:
  `--matlab_out=namespace=myapp.pb,runtime_namespace=myapp.runtime:generated`. They are the
  options `Namespace` and `RuntimeNamespace` from above.
- After installing the toolbox file, the scripts are in the folder `bin` of the toolbox;
  `fullfile(fileparts(fileparts(which("protogen.generate"))), "bin")` returns it.

To generate without MATLAB, e.g. in a build pipeline, let `protoc` write a descriptor set there
and pass it to `protogen.generate` with the option `DescriptorSet` where MATLAB is available.

## How proto types appear in MATLAB

| proto | MATLAB |
|---|---|
| `double`, `float` | `double`, `single` |
| `int32`, `sint32`, `sfixed32` | `int32` |
| `int64`, `sint64`, `sfixed64` | `int64` |
| `uint32`, `fixed32` / `uint64`, `fixed64` | `uint32` / `uint64` |
| `bool` | `logical` |
| `string` | string scalar |
| `bytes` | `uint8` row |
| enum | `int32` number; the enum class converts with `toName`, `fromName` and `values`; `jsonNames` lists the names that differ in JSON |
| message | struct, `[]` if not set |
| field with presence, member of a `oneof` | value, `[]` if not set; a `bytes` field that is set to the empty value is an empty `uint8` array |
| `repeated` number, bool, enum | column of the class above |
| `repeated string` | string column |
| `repeated bytes` | cell column of `uint8` rows |
| `repeated` message | struct column |
| `map<K, V>` | `dictionary`; `bytes` values are cells |
| service | class with `rpcs()`, which lists the methods and their message classes |

64-bit integers keep all their digits, also in JSON, because they are never converted to
`double`.

Protocol buffers have no missing text. `encode` and `toJson` therefore reject the string
`missing`, e.g. from an empty cell of a table, with `protobuf:message:invalidValue`. Set such a
field to `""`, or to `[]` if it has presence, and leave the value out of a list or a map.

`NaN` is a value of `double` and `float` only. MATLAB would turn it into the integer 0, so that a
missing measurement arrives as a measured zero. `encode` and `toJson` therefore reject it in
integer, `bool`, enum and `bytes` fields with the same error. A field that is `[]` is not set, and
the receiver sees its default value. Other numbers are converted as MATLAB does it: 2.7 becomes 3,
and what is too large becomes the largest value of the type.

A nested type keeps its name of the schema: the message `Outer.Inner` of the package `pkg` is
the class `pkg.Outer.Inner`. MATLAB has no nested classes, so the class `Inner` lies in a
namespace that is named like the class `Outer`, in the folder `+pkg/+Outer` next to
`+pkg/Outer.m`. A nested type must not be named like a static method of a generated class, e.g.
`decode`, because MATLAB would find the type instead of the method; the generator rejects such
a schema.

Every message has the additional field `unknownFields`. It keeps the encoding of fields that the
schema does not know, so that they are written back unchanged.

## Supported

- **Syntax:** proto2, proto3 and the editions 2023, 2024 and 2026. The generator works with the
  features of editions internally and treats proto2 and proto3 as fixed sets of features.
  The editions 2024 and 2026 kept the defaults of the features that decide about the encoding;
  what they added (naming style, symbol visibility, size limits) is checked by `protoc` itself
  and does not change the generated code. `protoc` must know the edition of your files: 27.0 for
  2023, 32.0 for 2024, 36.0 for 2026.
- **Fields:** all scalar types, enums, nested and recursive messages, imports, `repeated` fields
  (packed and expanded, both accepted when reading), `optional`, `required`, `oneof`, maps,
  groups and the delimited message encoding.
- **Enums:** open and closed. A number that a closed enum does not name is kept as unknown
  field, as the specification demands. `fromJson` rejects such a number, because JSON has no
  unknown fields; with `IgnoreUnknownFields` it is left out. If the schema gives a value another
  name in JSON (`(pb.enumvalue.json).string`, edition 2026), `toJson` writes that name, and
  `fromJson` reads both.
- **Unknown fields** are preserved. This includes proto2 extensions, which have no fields of
  their own.
- **Merging:** an embedded message that arrives in several parts is merged, so two encoded
  messages written one after the other read as one.
- **Default values:** a field that is not set is `[]`, so that it can be told from one that is
  set. `get` returns the value of a field, or its default if the field is not set: the default
  that the schema names (`[default = 7]` in proto2 and editions), else the zero of the type or
  the first value of the enum. `withDefaults` returns the whole message with these defaults, and
  `schema()` names the default of every field.

  ```matlab
  person = com.example.Person.decode(bytes);
  isempty(person.age)                                % true: the sender did not set it
  com.example.Person.get(person, "age")              % 0, the default of the schema
  person = com.example.Person.withDefaults(person);
  person.age                                         % 0 as well; now in the message itself
  ```

  The libraries of C++, Java and Python return the default when a field is read and tell with
  a method of its own (`has_age`, `HasField`) whether it is set. Here it is the other way
  round, as in Rust and Go: the field tells whether it is set, and `get` returns the default.
- **JSON:** the complete mapping including the well-known types `Timestamp`, `Duration`,
  `FieldMask`, `Struct`, `Value`, `ListValue`, `Any` and the wrappers.
- **Services:** described by a class per service; no transport.

Not supported:

- gRPC or any other transport for services
- access to proto2 extensions by name (they survive as unknown fields); this is not planned for
  version 1.x
- bytes that are no valid UTF-8 in a `string` field of a proto2 file are replaced by U+FFFD when
  the message is read, because a MATLAB string cannot keep them; proto3 and editions files
  reject such a message, as their specification demands
- options of your own (custom options) are not evaluated

## Known issues

- **Extensions.** A field that a proto2 or editions file declares with `extend` is no field of
  the MATLAB struct. Its bytes are kept among the unknown fields and written back unchanged,
  but there is no access by name, JSON does not know the name `"[package.extension]"`
  (`fromJson` rejects it as unknown field, `toJson` leaves the extension out), and the text of
  an extension of the type `string` is not checked for valid UTF-8. Three conformance
  tests of protobuf fail for this reason (`tests/conformance/failure_list.txt`).
- **Very long names.** MATLAB allows names of 2048 characters since R2025a and of 63 before. The
  release that runs `protogen.generate` decides: it rejects a file with a longer name of a
  message, enum, service, field or package part with `protogen:generate:invalidName`, and with it
  every file that imports it. Code with names of more than 63 characters needs R2025a or newer.
  Names of types and package parts are also names of files and end at 253 characters. Nesting
  does not add up, because every level is a namespace of its own.
- **Names that no MATLAB class can have.** A message, enum or service cannot be named `ans`,
  `enumeration`, `events`, `methods` or `properties`, nor like a static method of its own class,
  e.g. a message `schema` or an enum `values` (the methods are listed under "Compatibility").
  `protogen.generate` rejects the file with `protogen:generate:invalidName` or
  `protogen:generate:nameClash`. Case matters: `Events` and `Schema` are fine.
- **The plugin of `protoc` is experimental.** `protoc --matlab_out` has never been run on
  Windows, and the CI runs the plugin scripts on no system; see "As a plugin of `protoc`".
  `protogen.generate` itself is tested on Linux, Windows and macOS.

## Compatibility

The versions follow [semantic versioning](https://semver.org/). Within a major version, code
that uses the toolbox keeps working. This holds for:

- **The names of the generated classes:** the namespace of the package, the name of the type,
  nested types in the namespace of their message, and the renaming of names that MATLAB cannot
  use.
- **The form of a message:** a struct with one field per field of the schema and
  `unknownFields`; `[]` for a field that is not set; the MATLAB types of the values as listed
  under "How proto types appear in MATLAB"; `dictionary` for maps.
- **The static methods of the generated classes** and their arguments: `new`, `decode`,
  `encode`, `toJson`, `fromJson`, `get`, `withDefaults` and `schema` of a message, `values`,
  `toName`, `fromName` and `jsonNames` of an enum, `rpcs` of a service. The struct that `schema` returns
  keeps its fields.
- **`protogen.generate`** with its options, and `protogen.version`.
- **The identifiers of the errors,** e.g. `protobuf:json:invalidValue`: a cause keeps its
  identifier.
- **MATLAB R2022b** as the oldest release that generated code needs, unless the schema has names
  of more than 63 characters, see "Known issues".

A minor version may add to all of this: a method, an option, a field of `schema()`, an error
identifier for a new cause, support for something that was rejected before. Code that was
generated by an older version keeps working, because it brings its own runtime functions;
generate it again to get the corrections of a newer version.

Not covered, and free to change in any version:

- the text of error messages and of the generated source code,
- the functions in `protogen.internal`, `protogen.runtime` and `protogen.descriptor`, and the
  runtime functions that are copied next to generated code: only generated code calls them,
- the plugin of `protoc` (`protoc-gen-matlab`, `protogen.plugin`), which is experimental,
- what is listed under "Not supported". Support for extensions is not planned for version 1.x
  in a way that would change existing messages.

## Performance

Repeated numeric fields are decoded and encoded without loops over the values. A packed field
with five million `sint64` values takes about half a second in each direction on a current
laptop. `tests/PerformanceTest.m` guards this, and `buildtool benchmark` reports the running
times of its tests.

## Development

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to report bugs and propose changes,
[SECURITY.md](SECURITY.md) how to report a vulnerability.

`buildtool` runs the Code Analyzer and the tests. GitHub Actions runs it on Linux, Windows and
macOS with the latest MATLAB, and the tests alone with R2022b (`.github/workflows/ci.yml`).
`buildtool coverage` runs the tests and writes the share of the statements that they run into
`build/coverage/summary.md`; the Linux job shows this text in the summary of its run. A further
job lets the conformance test runner of protobuf judge the generated code
(`tests/conformance/README.md`).

- `tests/GeneratorTest.m` generates code for the schemas in `tests/protos` and compares it with
  the files in `tests/reference`. These were written by the Python library of protocol buffers
  (`tests/tools/make_reference.py`); the generated code must decode them, write the same bytes
  and read the reference JSON.
- Two tests of `GeneratorTest` are fuzzing: they feed the generated code with reference
  messages that are changed at random places and with random valid messages. The environment
  variable `PROTOGEN_FUZZ_ROUNDS` sets the number of inputs for a longer run,
  `PROTOGEN_FUZZ_SEED` the seed for other inputs. GitHub Actions runs them every week with 2000
  inputs per test and a new seed (`.github/workflows/fuzzing.yml`).
- `protocRunsPlugin` lets `protoc` run `toolbox/bin/protoc-gen-matlab`, which starts a second
  MATLAB and takes about 15 seconds. On GitHub Actions it is skipped, unless the repository has a
  [batch licensing token](https://www.mathworks.com/support/batch-tokens.html) in the secret
  `MLM_LICENSE_TOKEN`.
- The schemas in the editions 2024 and 2026 need `protoc` 32 and 36. The tests prefer a `protoc`
  that is unpacked to `build/protoc-<version>/bin` (the folder `build` is not committed) to the
  installed one, and skip what the `protoc` they find is too old for.
- The generator reads the schema that `protoc` provides with classes that it generated itself
  from `google/protobuf/descriptor.proto` (`toolbox/+protogen/+descriptor`). After a change of
  the generator or a new version of `protoc`, create them again, note the version of `protoc` in
  `tests/reference/descriptor-protoc.txt` and commit the result:

  ```matlab
  protogen.generate("google/protobuf/descriptor.proto", OutputFolder="toolbox", ...
      Namespace="protogen.descriptor", RuntimeNamespace="protogen.runtime");
  ```

  If these classes are missing, a small reader written by hand takes over
  (`protogen.internal.bootstrapDescriptorSet`), which knows just enough to generate them.

## License

BSD 3-Clause, see [LICENSE](LICENSE). The generated code may be used under any terms; the copied
runtime functions keep their license notice.

The classes in `toolbox/+protogen/+descriptor` are generated from `descriptor.proto` of Protocol
Buffers, Copyright 2008 Google LLC, see [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).

MATLAB is a registered trademark of The MathWorks, Inc. See
[mathworks.com/trademarks](https://www.mathworks.com/trademarks) for a list of additional
trademarks. Protocol Buffers were developed by Google. This project is not affiliated with or
endorsed by MathWorks or Google.
