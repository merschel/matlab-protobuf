# Changelog

All versions of Protocol Buffers for MATLAB. The version numbers follow
[semantic versioning](https://semver.org/); the README says under "Compatibility" what a major
version keeps stable.

## 1.2.0

Rejects schemas and values that went wrong silently before, and corrects the JSON of times and
durations. Generate your code again to get all of it, because the runtime functions are copied
into it.

### Rejected now

What is listed here ended in lost data or in classes that do not work. Now there is an error that
names the cause.

- **Missing text.** `encode` and `toJson` throw `protobuf:message:invalidValue` for the string
  `missing`, e.g. from an empty cell of a table. `encode` left the field out or wrote empty text,
  and `toJson` wrote `null`, so that the receiver could not see that something was missing. Set
  such a field to `""`, or to `[]` if it has presence. `encode` also rejects an array of empty
  texts in a singular field, as `toJson` did already.
- **`NaN` in integer, `bool`, enum and `bytes` fields.** `encode` and `toJson` throw
  `protobuf:message:invalidValue`, also for lists, maps and well-known types such as `Timestamp`.
  `NaN` became 0, so that the receiver took a missing value for a measured zero; in a `bool` field,
  `encode` left it out. Set such a field to `[]`, and leave the value out of a list or a map.
  `double` and `float` fields hold `NaN` as before, and other numbers are still rounded and limited
  to the range of the type.
- **Types with a name that no MATLAB class can have.** `protogen.generate` rejects a message,
  enum or service that is named `ans`, `enumeration`, `events`, `methods` or `properties`
  (`protogen:generate:invalidName`), or like a static method of its own class, e.g. a message
  `schema` or an enum `values` (`protogen:generate:nameClash`). Some of these classes worked in
  part. Case matters: `Events` and `Schema` are fine.
- **Types that would replace a runtime function.** A message `splitFields` in the namespace of the
  runtime functions was written over the function of that name, and no message could be read any
  more. `protogen.generate` now throws `protogen:generate:nameClash`; the option
  `RuntimeNamespace` is the way out.
- **Wrong members of an `Any` in JSON.** If the packed type has a JSON form of its own, e.g.
  `Duration`, `fromJson` ignored unknown members next to `@type` and `value`. It now throws
  `protobuf:json:unknownField`, as for every other message, unless `IgnoreUnknownFields` is set.
  `value` given twice is `protobuf:json:invalidValue`, and so is `@type` given twice in any `Any`;
  the first one won silently.
- **Several values in a well-known type.** `toJson` throws `protobuf:message:invalidValue` for an
  array in a singular field of the wrapper types, `Value` and `Any`, as `encode` does.

### Fixed

- **Packages may be named like a variable of the generated code,** e.g. `items` or `bytes`. MATLAB
  took the call of a class in such a package for a use of the variable, so that messages with
  fields of these types could not be read or written.
- **Times and durations that are no whole numbers.** `encode` rounds the seconds and nanos of
  `Timestamp` and `Duration`; `toJson` did not, and wrote a duration of 1.5 seconds as
  `"1.500000e+00s"`, which no reader accepts. A time could differ from its bytes by a second. Now
  both write the same value.
- **Keys of maps with integer or `bool` keys in JSON.** `encode` converts a key to the type of the
  schema; `toJson` wrote it as it was, e.g. `"2.7"` or, for a `bool` key, `"1"`, which `fromJson`
  rejects. Now both write the same key.
- **Fields of well-known types that were cleared with `[]`** are written by `toJson` with their
  default value. They ended in an error of MATLAB.
- **`-0` in JSON** is read as zero in fields of the types `uint64` and `fixed64` too. The whole
  message was rejected.
- **Folders with the separator of paths in their name.** `protoc` takes a folder `a:b`, on Windows
  `a;b`, for two folders and then reported one that does not exist. `protogen.generate` now names
  the folder in the error `protogen:generate:invalidFolder`.
- **Field names with a leading underscore** become two characters longer in MATLAB: `_a` is the
  field `x_a_`. A name of 62 characters became one of 64, which releases before R2025a do not
  allow. They now reject it. A field name of exactly 63 characters is no longer rejected.

### New

- **Warnings of `protoc` are shown,** e.g. for an unused import, as MATLAB warning
  `protogen:protoc:warning`. `warning("off", "protogen:protoc:warning")` turns them off.
- **Names of more than 63 characters** can be generated with R2025a or newer, which allow 2048.
  The release that runs `protogen.generate` decides. The generated code then needs R2025a too; all
  other code runs with R2022b as before. Names of types and package parts end at 253 characters,
  because they are names of files.

## 1.1.1

Fixes a loss of data in fields of closed enums. Generate your code again to get the fix, because
it is in the generated classes.

### Fixed

- **A number that a closed enum does not name no longer hides the value of the field.** If a
  singular field, or a `oneof`, arrived with a named and an unnamed number, `decode` looked at the
  last one only. An unnamed number behind a value left the field, or the whole `oneof`, not set;
  one in front of a value was lost. Now the last named value counts and every unnamed number is
  kept in `unknownFields`, as in other implementations. This also happened without unusual
  input: a message of a newer schema was read, its enum field or another member of the `oneof`
  was set, and the message was written and read again. Closed are the enums of proto2 and those
  with `features.enum_type = CLOSED`; open enums, `repeated` fields and maps were not affected.

## 1.1.0

Closes two security gaps and adds the JSON names of enum values. Generate your code again to get
all of it, because the runtime functions are copied into it.

### Security

- **File names are no arguments of `protoc` any more.** `protoc` takes a name that starts with
  `@` as a file of further arguments, and one that starts with `-` as an option. A proto file
  named, for example, `@args.proto` could therefore make `protogen.generate` write files into
  other folders or start a program. `protogen.generate` now puts `./` in front of such names,
  so that they are read as proto files. Names with a folder in front, such as
  `schemas/@args.proto`, were not affected.
- **`toJson` limits how deeply `Any` are nested.** The bytes of an `Any` are decoded only when the
  message is written as JSON. A chain of about 30,000 `Any`, 800 kB in size, ended in the error
  `MATLAB:lang:StackOverflow`. Beyond 200 levels, `toJson` now throws
  `protobuf:json:invalidValue`. `fromJson` reads at most 100 nested messages, so nothing that it
  reads is rejected.

### New

- **JSON names of enum values.** Edition 2026 can give an enum value another name in JSON with
  the option `(pb.enumvalue.json).string`. `toJson` writes that name, and `fromJson` reads it as
  well as the declared one. Every enum class has the new method `jsonNames`, which lists the
  names that differ; `toName` and `fromName` know the declared names only, as before.
- **Tested with protobuf 37.0:** 5815 of 5822 conformance tests pass, all required ones among
  them. The 3 that fail need extensions; the runner skips 4 for the edition `UNSTABLE`.

### Project

- `SECURITY.md` says how to report a vulnerability, `CONTRIBUTING.md` how to report bugs and
  propose changes.
- The CI passes the coverage of the tests on to Codecov, and a weekly run tries 2000 random
  inputs per test with a new seed. The README shows both as badges.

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
