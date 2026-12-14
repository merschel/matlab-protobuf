# Security

## Reporting a vulnerability

Please do not open a public issue for a vulnerability. Report it privately through GitHub:
[Report a vulnerability](https://github.com/merschel/matlab-protobuf/security/advisories/new).
Only the maintainer can read the report.

Helpful are the version (`protogen.version()`), the release of MATLAB, and the smallest `.proto`
file or message that shows the problem.

You get an answer within 14 days. Once a fix is released, the vulnerability is published as a
security advisory of this repository and named in [CHANGELOG.md](CHANGELOG.md), with credit to
you if you wish.

## Supported versions

Fixes are made for the latest version only. Generated code contains a copy of the runtime
functions, so after an update generate your code again to get the fix.

## What counts as a vulnerability

The generated code reads messages that may come from anywhere, and the generator reads schemas
that somebody else may have written. These are vulnerabilities, for example:

- a message, binary or JSON, that makes the generated code run other code, or that takes time or
  memory out of all proportion to its size,
- a schema whose text becomes code in the generated files, or that makes the generator write
  outside of its output folder,
- the name of a file or folder that is run as a command.

A message that is read wrongly, or that ends in an unexpected error, is a bug. Please report it
as an [issue](https://github.com/merschel/matlab-protobuf/issues).
