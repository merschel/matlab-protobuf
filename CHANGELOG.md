# Changelog

All versions of Protocol Buffers for MATLAB. The version numbers follow
[semantic versioning](https://semver.org/); the README says under "Compatibility" what a major
version keeps stable.

## 1.0.2

Fixes the reading of JSON. Generate your code again to get the fix, because the runtime functions
are copied into it.

- **Digits of other scripts in JSON are rejected.** Arabic-Indic or full-width digits were
  accepted in times, durations and numbers of enum values, and an integer written with them as
  text ended in an error of MATLAB. JSON allows the digits 0 to 9 only; anything else now throws
  `protobuf:json:invalidValue` or `protobuf:json:malformed`. `fromName` of the enum classes
  rejects them with `protobuf:enum:unknownName`.
- **Tested with protobuf 37.0:** 5798 of 5822 conformance tests pass. The others need extensions,
  the edition `UNSTABLE` or the JSON names that edition 2026 can give to enum values, which the
  README now lists under "Known issues".
- **Notice for the descriptor classes:** `THIRD_PARTY_NOTICES.txt` names Google's copyright for
  the classes that are generated from `descriptor.proto`.

## 1.0.1

Generator, runtime and generated code are the same as in 1.0.0; there is no need to generate
code again.

- **Description of the toolbox:** it now says that a message is a plain struct.
- **Citation:** `CITATION.cff` says how to cite the toolbox; GitHub offers it as "Cite this
  repository".
- **Installation:** the README names the Add-On Explorer, which installs the toolbox from File
  Exchange.

## 1.0.0

The first version.

- **Code generator** `protogen.generate` for proto2, proto3 and the editions 2023, 2024 and
  2026. `protoc` parses the proto files; the generator writes one MATLAB class per message,
  enum and service.
- **Generated code without dependencies:** plain MATLAB code for R2022b or newer, with its
  runtime functions next to it. No Java, no Python, no MEX files, no toolboxes.
- **Messages are structs.** A field that is not set is `[]`; `withDefaults` and `get` return the
  default values of the schema. Maps are `dictionary`, 64-bit integers keep all their digits.
- **Nested types keep their names:** `Outer.Inner` is the class `pkg.Outer.Inner`.
- **Binary encoding:** all field types, packed and expanded repeated fields, groups and the
  delimited encoding, maps, unknown fields, merging of messages that arrive in parts.
- **JSON mapping** with the well-known types `Timestamp`, `Duration`, `FieldMask`, `Struct`,
  `Value`, `ListValue`, `Any` and the wrappers.
- **Tested** with the conformance tests of protobuf (5642 of 5649 pass; the others need
  extensions or the edition `UNSTABLE`), against the protobuf libraries of twelve other
  languages, and with the proto files of protobuf, OpenTelemetry and the Google APIs.

Not part of this version: gRPC or any other transport, extensions, custom options and the text
format. The plugin for `protoc` (`protoc --matlab_out`) is experimental.
