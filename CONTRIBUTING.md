# Contributing

Bug reports, ideas and code are welcome, in English or German.

## Bugs and ideas

Open an [issue](https://github.com/merschel/matlab-protobuf/issues). For a bug, name the version
(`protogen.version()`) and the release of MATLAB, and add the smallest `.proto` file and message
that show it. Report a vulnerability privately instead, see [SECURITY.md](SECURITY.md).

## Changes to the code

Changes arrive as pull requests to the branch `main`. For anything bigger than a fix, open an
issue first, so that the direction is clear before you spend time on it.

1. Fork the repository and create a branch.
2. Make the change. [AGENTS.md](AGENTS.md) describes how the generator works, the style of the
   code and what must be created again after a change. It is written for coding agents, but it
   holds for everybody.
3. Add tests: new functionality needs tests that cover it, and a fix needs a test that fails
   without it.
4. Run `buildtool` in the project folder. The Code Analyzer must report nothing, and all tests
   must pass. The tests need `protoc`, see "Development" in [README.md](README.md#development).
5. Open the pull request and say what changes and why. The CI runs the tests on Linux, Windows
   and macOS and with MATLAB R2022b.

A change must keep what the README promises under [Compatibility](README.md#compatibility), and
generated code must need nothing but base MATLAB.

Contributions are published under the [license](LICENSE) of the project.
