#!/usr/bin/env bash
# download-protoc.sh  Unpack protoc to build/protoc-<version>, where the tests look for it.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# Run from the project root on a runner of GitHub Actions. The version is the
# one that the descriptor classes were generated with, so that the test that
# compares them is not skipped.
set -euo pipefail

version=$(sed -n '1s/^libprotoc //p' tests/reference/descriptor-protoc.txt | tr -d '\r')
case "$RUNNER_OS-$RUNNER_ARCH" in
    Linux-X64) platform=linux-x86_64 ;;
    Linux-ARM64) platform=linux-aarch_64 ;;
    macOS-X64) platform=osx-x86_64 ;;
    macOS-ARM64) platform=osx-aarch_64 ;;
    Windows-X64) platform=win64 ;;
    *)
        echo "There is no protoc for $RUNNER_OS-$RUNNER_ARCH." >&2
        exit 1
        ;;
esac

archive="$RUNNER_TEMP/protoc.zip"
curl --fail --silent --show-error --location --output "$archive" \
    "https://github.com/protocolbuffers/protobuf/releases/download/v$version/protoc-$version-$platform.zip"
mkdir -p "build/protoc-$version"
unzip -q "$archive" -d "build/protoc-$version"
"build/protoc-$version/bin/protoc" --version
