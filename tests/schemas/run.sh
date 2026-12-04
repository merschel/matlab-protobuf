#!/usr/bin/env bash
# run.sh  Try the generator with public collections of proto files.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# Usage, from anywhere:
#   tests/schemas/run.sh sources   download and unpack the collections
#   tests/schemas/run.sh matlab    MATLAB generates code for them and tries it (needs matlab on the PATH)
#   tests/schemas/run.sh all       both in this order
#
# Everything is written below build/schemas; the report is
# build/schemas/summary.md. See README.md.
set -euo pipefail

SCHEMAS=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
PROJECT=$(CDPATH='' cd -- "$SCHEMAS/../.." && pwd)
BUILD="$PROJECT/build/schemas"
# The files of protobuf have the version of the protoc of the tests.
PROTOBUF_VERSION=$(sed -n '1s/^libprotoc //p' "$PROJECT/tests/reference/descriptor-protoc.txt" | tr -d '\r')
OPENTELEMETRY_VERSION=1.11.1
# googleapis has no releases; this is its state of 2026-12-03.
GOOGLEAPIS_COMMIT=8630e245fdf1c06def10bc50bbe77ced58ba537c

# Download an archive and unpack it, if its checksum is the committed one.
fetch() {
    local url=$1 name=$2 expected actual
    mkdir -p "$BUILD/download"
    expected=$(awk -v name="$name" '$2 == name { print $1 }' "$SCHEMAS/sources-sha256.txt")
    if [ -z "$expected" ]; then
        echo "There is no checksum for $name in tests/schemas/sources-sha256.txt." >&2
        exit 1
    fi
    if [ ! -f "$BUILD/download/$name" ]; then
        curl --fail --silent --show-error --location --output "$BUILD/download/$name" "$url"
    fi
    if command -v sha256sum > /dev/null 2>&1; then
        actual=$(sha256sum < "$BUILD/download/$name" | cut -d ' ' -f 1)
    else
        actual=$(shasum -a 256 < "$BUILD/download/$name" | cut -d ' ' -f 1)
    fi
    if [ "$actual" != "$expected" ]; then
        echo "The checksum of $name is $actual, expected was $expected." >&2
        exit 1
    fi
    # The archives may hold a .gitmodules that nothing here needs.
    tar -xzf "$BUILD/download/$name" -C "$BUILD" --exclude='.gitmodules'
}

# Older unpacked versions are removed, because MATLAB takes the folders by
# their name without the version.
sources() {
    rm -rf "$BUILD"/protobuf-* "$BUILD"/opentelemetry-proto-* "$BUILD"/googleapis-*
    fetch "https://github.com/protocolbuffers/protobuf/releases/download/v$PROTOBUF_VERSION/protobuf-$PROTOBUF_VERSION.tar.gz" \
        "protobuf-$PROTOBUF_VERSION.tar.gz"
    fetch "https://github.com/open-telemetry/opentelemetry-proto/archive/refs/tags/v$OPENTELEMETRY_VERSION.tar.gz" \
        "opentelemetry-proto-$OPENTELEMETRY_VERSION.tar.gz"
    fetch "https://github.com/googleapis/googleapis/archive/$GOOGLEAPIS_COMMIT.tar.gz" \
        "googleapis-$GOOGLEAPIS_COMMIT.tar.gz"
}

run_matlab() {
    local statement
    statement="addpath('$PROJECT/toolbox', '$SCHEMAS/matlab'); collections = schematest.corpora(); addpath(collections.outputFolder); schematest.run(collections);"
    matlab -batch "$statement"
}

main() {
    [ $# -eq 1 ] || { sed -n '2,12p' "$0"; exit 1; }
    case $1 in
        sources) sources ;;
        matlab) run_matlab ;;
        all)
            sources
            run_matlab
            ;;
        *) sed -n '2,12p' "$0"; exit 1 ;;
    esac
}

main "$@"
