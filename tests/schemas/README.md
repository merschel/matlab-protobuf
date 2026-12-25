# Public schemas

The schemas in `tests/protos` were written for the tests. These tests try the generator with
proto files that others wrote: many files, deep imports, long and unusual names, custom options.
They are not part of `buildtool`, because the files must be downloaded; `run.sh` runs them.

## Collections

| Collection | Source | What it holds |
|---|---|---|
| protobuf | the files that ship with protobuf 37.0, `src/google/protobuf/*.proto` | proto2, proto3 and editions with groups, extensions, custom options and names of every kind; the unit tests of protobuf itself |
| opentelemetry | `opentelemetry-proto` 1.11.1 | proto3 with services: traces, metrics, logs, profiles |
| googleapis | `googleapis` as of 2026-12-03, 15 folders | the common types of the Google APIs (`google/api`, `google/type`, `google/rpc`) and the APIs of Pub/Sub, Storage, Firestore, Spanner, Bigtable, KMS, Monitoring, Datastore, Vision, IAM and Logging |

## What is checked

`schematest.checkCorpus` does this for every collection:

1. Every proto file is translated on its own, with its imports, so that a file that cannot be
   translated does not hide the others.
2. The files that could be translated are translated in one call, which also finds names that
   collide between files.
3. The Code Analyzer checks the generated code with the rules of the project. The naming rules
   are left out, because the names of classes and fields are those of the schema.
4. Every method of every generated class is called. A new message and two messages with random
   fields pass through the binary encoding and JSON (see `tests/+fuzz`); the names and numbers of
   an enum must belong together; a service lists its methods.

## Result

With `protoc` 37.0, on 2026-12-25:

| Collection | Proto files | translated | Classes | work | Code Analyzer issues |
|---|---:|---:|---:|---:|---:|
| protobuf | 78 | 75 | 1038 | 1038 | 0 |
| opentelemetry | 11 | 11 | 72 | 72 | 0 |
| googleapis | 130 | 130 | 1465 | 1465 | 0 |

All 2575 generated classes work, and no names collide. Three files of protobuf are rejected, each
with an error of the generator that names the cause:

| Cause | Files | Kind |
|---|---:|---|
| A field name has 63 characters or more | 1 | a test of protobuf with a name of 110 characters |
| The file has no package and the option `Namespace` is not given | 2 | as documented |

**Nested types.** Until 2026-12-04, the class of a nested type joined the names of all enclosing
messages, and 18 files were rejected because such a name exceeded the 63 characters of MATLAB:
`google/api/metric.proto` with
`MetricDescriptor.MetricDescriptorMetadata.TimeSeriesResourceHierarchyLevel` and the files that
import it, three more types of googleapis and one of protobuf. A nested type is now a class in
the namespace of its message, so every level has its own 63 characters. Among the 2575 types,
none is named like a static method of its enclosing class, which the generator would reject.

## Running the tests

```
tests/schemas/run.sh all
```

or step by step: `sources`, `matlab`. Needed are `curl`, `matlab` on the path and the `protoc`
of the tests in `build/protoc-<version>`. The first step downloads three archives from GitHub,
14 MB for googleapis, and checks them against `sources-sha256.txt`. The second step takes about
six minutes and writes the tables above to `build/schemas/summary.md`.

Without `matlab` on the path, run the step `matlab` in an open MATLAB, from the project folder:

```matlab
addpath("toolbox", "tests", "tests/schemas/matlab");
collections = schematest.corpora();
addpath(collections.outputFolder);
schematest.run(collections);
```

## Another version of a collection

The versions of OpenTelemetry and googleapis are named at the top of `run.sh`, the one of
protobuf follows `tests/reference/descriptor-protoc.txt`. After changing one, add the checksum
of its archive to `sources-sha256.txt`; `run.sh sources` names the archive whose checksum is
missing. The folders of googleapis that are tried are listed in `schematest.corpora`.

## Files

| File | Purpose |
|---|---|
| `run.sh` | downloads the collections and starts MATLAB |
| `matlab/+schematest/corpora.m` | the collections: their folders, proto files and output folders |
| `matlab/+schematest/checkCorpus.m` | translates one collection, checks and tries the generated code |
| `matlab/+schematest/run.m` | runs all collections and writes the report |
| `matlab/+schematest/report.m` | the report as Markdown |
| `sources-sha256.txt` | checksums of the archives that may be unpacked |
