# Changelog

All versions of Protocol Buffers for MATLAB. The version numbers follow
[semantic versioning](https://semver.org/); the README says under "Compatibility" what a major
version keeps stable.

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
