#!/usr/bin/env bash
# run.sh  Conformance tests of protobuf for matlab-protobuf.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# Usage, from anywhere:
#   tests/conformance/run.sh runner   download the sources of protobuf and build its test runner
#   tests/conformance/run.sh record   the runner sends its requests, which are recorded
#   tests/conformance/run.sh matlab   MATLAB answers the requests (needs matlab on the PATH)
#   tests/conformance/run.sh replay   the runner judges the responses of MATLAB
#   tests/conformance/run.sh all      everything in this order
#
# Everything is built below build/conformance. The runner needs cmake and a
# C++ compiler, the other steps python3. The runner starts its test program
# with fork, so there is no Windows. See README.md.
set -euo pipefail

CONFORMANCE=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
PROJECT=$(CDPATH='' cd -- "$CONFORMANCE/../.." && pwd)
BUILD="$PROJECT/build/conformance"
# The sources have the version of the protoc that the descriptor classes were made with.
VERSION=$(sed -n '1s/^libprotoc //p' "$PROJECT/tests/reference/descriptor-protoc.txt" | tr -d '\r')
PROTOC="${PROTOC:-$PROJECT/build/protoc-$VERSION/bin/protoc}"
SOURCES="$BUILD/protobuf-$VERSION"
RUNNER="$BUILD/cmake-build/conformance_test_runner"
REQUESTS="$BUILD/requests.bin"
RESPONSES="$BUILD/responses.bin"
# Recommended tests count like required ones. The test messages of the
# edition UNSTABLE are left out: the generator does not support it.
RUNNER_OPTIONS=(--maximum_edition 2026 --enforce_recommended)

# Download an archive and unpack it, if its checksum is the committed one.
fetch() {
    local url=$1 name=$2 target=$3 expected actual
    mkdir -p "$BUILD/download" "$target"
    expected=$(awk -v name="$name" '$2 == name { print $1 }' "$CONFORMANCE/sources-sha256.txt")
    if [ -z "$expected" ]; then
        echo "There is no checksum for $name in tests/conformance/sources-sha256.txt." >&2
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
    # The archives hold a .gitmodules that nothing here needs.
    tar -xzf "$BUILD/download/$name" -C "$target" --exclude='.gitmodules'
}

# The runner is part of the sources of protobuf. Its two dependencies are
# unpacked next to it in the versions that these sources name, so that cmake
# neither clones them nor takes other versions that happen to be installed.
# The protoc of the tests has the version of the sources and generates the C++
# code of the test messages, so that protoc itself need not be built.
# Up to protobuf 36, jsoncpp became a shared library, which the runner loads
# when it starts; since 37, it is linked into the runner. A shared library is
# written to cmake-build/lib, so that the CI can keep it with the runner.
build_runner() {
    local abseil jsoncpp
    fetch "https://github.com/protocolbuffers/protobuf/releases/download/v$VERSION/protobuf-$VERSION.tar.gz" \
        "protobuf-$VERSION.tar.gz" "$BUILD"
    abseil=$(sed -n 's/^set(abseil-cpp-version "\(.*\)")$/\1/p' "$SOURCES/cmake/dependencies.cmake")
    jsoncpp=$(sed -n 's/^set(jsoncpp-version "\(.*\)")$/\1/p' "$SOURCES/cmake/dependencies.cmake")
    fetch "https://github.com/abseil/abseil-cpp/archive/refs/tags/$abseil.tar.gz" \
        "abseil-cpp-$abseil.tar.gz" "$BUILD/deps"
    fetch "https://github.com/open-source-parsers/jsoncpp/archive/refs/tags/$jsoncpp.tar.gz" \
        "jsoncpp-$jsoncpp.tar.gz" "$BUILD/deps"
    cmake -S "$SOURCES" -B "$BUILD/cmake-build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_STANDARD=17 \
        -Dprotobuf_BUILD_CONFORMANCE=ON -Dprotobuf_BUILD_TESTS=OFF -Dprotobuf_BUILD_EXAMPLES=OFF \
        -Dprotobuf_WITH_ZLIB=OFF -Dprotobuf_BUILD_LIBUPB=OFF -DWITH_PROTOC="$PROTOC" \
        -DCMAKE_LIBRARY_OUTPUT_DIRECTORY="$BUILD/cmake-build/lib" \
        -Dprotobuf_FORCE_FETCH_DEPENDENCIES=ON -DABSL_PROPAGATE_CXX_STD=ON \
        -DFETCHCONTENT_SOURCE_DIR_ABSL="$BUILD/deps/abseil-cpp-$abseil" \
        -DFETCHCONTENT_SOURCE_DIR_JSONCPP="$BUILD/deps/jsoncpp-$jsoncpp"
    # One compiler per processor: without a number, cmake starts all of them at
    # once, which takes more memory than a runner of the CI has.
    cmake --build "$BUILD/cmake-build" --target conformance_test_runner --parallel "$(getconf _NPROCESSORS_ONLN)"
}

# The requests are appended by testee.py, so the file must not exist before.
record() {
    rm -f "$REQUESTS"
    "$RUNNER" "${RUNNER_OPTIONS[@]}" "$CONFORMANCE/testee.py" record "$REQUESTS"
}

# The same statements run in the CI, see .github/workflows/ci.yml.
run_matlab() {
    local statement
    statement="addpath('$PROJECT/toolbox', '$CONFORMANCE/matlab'); addpath(conformancetest.generateClasses('$SOURCES', '$BUILD/matlab-classes', '$PROTOC')); conformancetest.respond('$REQUESTS', '$RESPONSES')"
    rm -f "$RESPONSES"
    matlab -batch "$statement"
}

# The runner fails if a test fails that failure_list.txt does not name, and
# also if a test of that list passes: the list is then to be shortened.
replay() {
    rm -rf "$BUILD/results"
    mkdir -p "$BUILD/results"
    "$RUNNER" "${RUNNER_OPTIONS[@]}" --failure_list "$CONFORMANCE/failure_list.txt" \
        --output_dir "$BUILD/results/" "$CONFORMANCE/testee.py" replay "$REQUESTS" "$RESPONSES"
}

main() {
    [ $# -eq 1 ] || { sed -n '2,15p' "$0"; exit 1; }
    case $1 in
        runner) build_runner ;;
        record) record ;;
        matlab) run_matlab ;;
        replay) replay ;;
        all)
            build_runner
            record
            run_matlab
            replay
            ;;
        *) sed -n '2,15p' "$0"; exit 1 ;;
    esac
}

main "$@"
