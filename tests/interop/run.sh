#!/usr/bin/env bash
# run.sh  Interop tests of matlab-protobuf against the protobuf libraries of other languages.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# Usage, from anywhere:
#   tests/interop/run.sh reference            build the reference inputs
#   tests/interop/run.sh matlab               MATLAB writes its files (needs matlab on the PATH)
#   tests/interop/run.sh LANGUAGE...          set up, build and run a language in both directions
#   tests/interop/run.sh matlab-check LANG... MATLAB reads what the languages wrote
#   tests/interop/run.sh all                  everything in this order
#
# Languages: python typescript javascript java kotlin cpp swift julia go rust csharp php.
# Everything is built below build/interop, including the caches of the package
# managers; only Julia installs its packages into the home folder, in ~/.julia.
# The lock files next to the sources pin the versions of the libraries. See
# README.md.
#
# If a language cannot be set up or run, the others still run, and the script
# ends with the exit status 1. A FAIL in the results does not change the status.
set -euo pipefail

INTEROP=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
PROJECT=$(CDPATH='' cd -- "$INTEROP/../.." && pwd)
BUILD="$PROJECT/build/interop"
PROTOC="${PROTOC:-$PROJECT/build/protoc-37.0/bin/protoc}"
PROTO_PATHS=("$PROJECT/tests/protos" "$INTEROP/protos")
PROTO_FILES=(alltypes.proto legacy.proto modern.proto wellknown.proto maps.proto presence.proto edges.proto)
# Files of edition 2026, which Go, Rust, Julia, protobufjs and the protoc of
# Homebrew do not know; the cases then report that the language has no type.
NEWEST_FILES=(jsonnames.proto)
CACHE="$BUILD/cache"
LANGUAGES=(python typescript javascript java kotlin cpp swift julia go rust csharp php)

proto_args() {
    local folder
    for folder in "${PROTO_PATHS[@]}"; do printf -- '--proto_path=%s\n' "$folder"; done
}

# Copy the sources of a language into its build folder and enter it.
enter() {
    mkdir -p "$BUILD/$1"
    cp -R "$INTEROP/$1/." "$BUILD/$1/"
    cd "$BUILD/$1"
}

# Run the program of a language in both directions and compare the results.
run_both() {
    local language=$1
    shift
    rm -rf "$BUILD/out/$language" "$BUILD/from-matlab/$language"
    "$@" encode "$BUILD/reference" "$BUILD/out/$language"
    if [ -d "$BUILD/out/matlab" ]; then
        "$@" check "$BUILD/reference" "$BUILD/out/matlab" "$BUILD/from-matlab/$language"
        python3 "$INTEROP/compare.py" "$language" "$BUILD" "$PROTOC"
    else
        echo "$language: MATLAB has not written its files yet; run '$0 matlab' and this language again."
    fi
}

setup_python() {
    enter python
    [ -d venv ] || python3 -m venv venv
    PIP_CACHE_DIR="$CACHE/pip" venv/bin/pip install --quiet --disable-pip-version-check \
        --require-hashes -r requirements.txt
    rm -rf gen && mkdir gen
    "$PROTOC" $(proto_args) --python_out=gen "${PROTO_FILES[@]}" "${NEWEST_FILES[@]}"
    PYTHONPATH="$PWD/gen" run_both python venv/bin/python interop.py
}

setup_typescript() {
    enter typescript
    npm_config_cache="$CACHE/npm" npm ci --silent --no-audit --no-fund
    rm -rf gen dist && mkdir gen
    "$PROTOC" $(proto_args) --plugin=protoc-gen-es=node_modules/.bin/protoc-gen-es --es_out=gen \
        --es_opt=target=ts,import_extension=js "${PROTO_FILES[@]}" "${NEWEST_FILES[@]}"
    node_modules/.bin/tsc -p .
    run_both typescript node dist/interop.js
}

setup_javascript() {
    enter javascript
    npm_config_cache="$CACHE/npm" npm ci --silent --no-audit --no-fund
    PROTO_PATH=$(IFS=:; echo "${PROTO_PATHS[*]}") run_both javascript node interop.js
}

export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@25}"
export GRADLE_USER_HOME="$CACHE/gradle"

# Generated Java classes, compiled together with the program by Gradle.
gradle_build() {
    rm -rf gen && mkdir gen
    "$PROTOC" $(proto_args) --java_out=gen "$@" "${PROTO_FILES[@]}" "${NEWEST_FILES[@]}"
    gradle --quiet --no-daemon --console=plain installDist
}

setup_java() {
    enter java
    gradle_build
    run_both java build/install/interop/bin/interop
}

setup_kotlin() {
    enter kotlin
    gradle_build --kotlin_out=gen
    run_both kotlin build/install/interop/bin/interop
}

# C++ uses the protobuf of Homebrew and its own protoc, because generated code
# and library must have the same version. The compiler of the Command Line
# Tools is used, because the one of Xcode needs its license accepted.
setup_cpp() {
    enter cpp
    local brew_protoc=/opt/homebrew/bin/protoc
    rm -rf gen && mkdir gen
    "$brew_protoc" $(proto_args) --cpp_out=gen "${PROTO_FILES[@]}"
    local tools=/Library/Developer/CommandLineTools
    "$tools/usr/bin/clang++" -isysroot "$tools/SDKs/MacOSX.sdk" -nostdinc++ -isystem "$tools/SDKs/MacOSX.sdk/usr/include/c++/v1" -std=c++17 -O1 -Igen interop.cc gen/*.pb.cc \
        $(pkg-config --cflags --libs protobuf) -o interop
    run_both cpp ./interop
}

# Swift uses the Command Line Tools, because Xcode needs its license accepted.
# protoc-gen-swift is built from the same package as the library.
setup_swift() {
    enter swift
    local swift=/Library/Developer/CommandLineTools/usr/bin/swift
    local paths=(--scratch-path "$BUILD/swift/.build" --cache-path "$CACHE/swiftpm" --config-path "$CACHE/swiftpm-config"
        --security-path "$CACHE/swiftpm-security" --disable-sandbox --build-system native)
    export DEVELOPER_DIR=/Library/Developer/CommandLineTools
    export CLANG_MODULE_CACHE_PATH="$CACHE/clang-modules"
    # An empty template, so that cloning the package copies no sample hooks.
    mkdir -p "$CACHE/git-template"
    export GIT_TEMPLATE_DIR="$CACHE/git-template"
    "$swift" build "${paths[@]}" --force-resolved-versions -c release --product protoc-gen-swift
    rm -rf Sources/Interop/Generated && mkdir -p Sources/Interop/Generated
    "$PROTOC" $(proto_args) --plugin=protoc-gen-swift="$BUILD/swift/.build/release/protoc-gen-swift" \
        --swift_out=Sources/Interop/Generated "${PROTO_FILES[@]}" "${NEWEST_FILES[@]}"
    "$swift" build "${paths[@]}" -c release --product Interop
    run_both swift "$BUILD/swift/.build/release/Interop"
}

# ProtoBuf.jl parses the proto files itself and does not know editions, so the
# edition files are left out; their cases then report that Julia has no type.
setup_julia() {
    enter julia
    julia --project=. -e 'using Pkg; Pkg.instantiate()'
    rm -rf gen && mkdir gen
    local folders
    folders=$(printf '"%s", ' "${PROTO_PATHS[@]}")
    julia --project=. -e "using ProtoBuf; protojl([\"alltypes.proto\", \"legacy.proto\", \"wellknown.proto\", \"presence.proto\", \"edges.proto\"], [${folders%, }], \"gen\")"
    run_both julia julia --project=. interop.jl
}

# protoc-gen-go is installed into the cache; the proto files have no go_package,
# so every file gets its package through an M option.
setup_go() {
    enter go
    export GOPATH="$CACHE/go" GOMODCACHE="$CACHE/go/mod" GOCACHE="$CACHE/go/build" GOBIN="$CACHE/go/bin"
    # go.mod and go.sum pin the module; protoc-gen-go comes from the same version.
    go install google.golang.org/protobuf/cmd/protoc-gen-go
    rm -rf gen && mkdir gen
    local file options=()
    for file in "${PROTO_FILES[@]}"; do options+=("--go_opt=M$file=interop/gen/${file%.proto}"); done
    "$PROTOC" $(proto_args) --plugin=protoc-gen-go="$GOBIN/protoc-gen-go" --go_out=gen \
        --go_opt=module=interop/gen "${options[@]}" "${PROTO_FILES[@]}"
    go build -mod=readonly -o interop .
    run_both go ./interop
}

# prost-build calls protoc itself and does not know editions, so build.rs
# leaves the edition files out.
setup_rust() {
    enter rust
    export CARGO_HOME="$CACHE/cargo" CARGO_TARGET_DIR="$BUILD/rust/target"
    PROTOC="$PROTOC" PROTO_PATH=$(IFS=:; echo "${PROTO_PATHS[*]}") cargo build --quiet --release --locked
    run_both rust "$CARGO_TARGET_DIR/release/interop"
}

setup_csharp() {
    enter csharp
    export DOTNET_CLI_HOME="$CACHE/dotnet" NUGET_PACKAGES="$CACHE/nuget" DOTNET_CLI_TELEMETRY_OPTOUT=1 \
        DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
    rm -rf gen && mkdir gen
    "$PROTOC" $(proto_args) --csharp_out=gen "${PROTO_FILES[@]}" "${NEWEST_FILES[@]}"
    # Locked: the package must be the one that packages.lock.json names.
    dotnet build --nologo --verbosity quiet -c Release -o bin -p:RestoreLockedMode=true
    run_both csharp dotnet bin/interop.dll
}

# protoc writes PHP code only for some files; the others are left out and their
# cases report that PHP has no class.
setup_php() {
    enter php
    export COMPOSER_HOME="$CACHE/composer" COMPOSER_CACHE_DIR="$CACHE/composer/cache"
    composer install --quiet --no-interaction
    rm -rf gen && mkdir gen
    local file
    # The PHP library comes without the classes of json_enumvalue_options.proto.
    for file in "${PROTO_FILES[@]}" google/protobuf/json_enumvalue_options.proto "${NEWEST_FILES[@]}"; do
        "$PROTOC" $(proto_args) --php_out=gen "$file" || echo "php: protoc writes no PHP code for $file"
    done
    composer dump-autoload --quiet
    run_both php php interop.php
}

run_matlab() {
    local statement="addpath('$PROJECT/toolbox', '$INTEROP/matlab'); protogen.generate([\"$PROJECT/tests/protos/\" + [\"alltypes\" \"legacy\" \"modern\" \"wellknown\" \"maps\" \"presence\"] + \".proto\", \"$INTEROP/protos/\" + [\"edges\" \"jsonnames\"] + \".proto\"], OutputFolder='$BUILD/matlab-classes', RuntimeNamespace='demo.runtime', ProtoPath=[\"$PROJECT/tests/protos\" \"$INTEROP/protos\"], Protoc='$PROTOC'); addpath('$BUILD/matlab-classes'); interop.writeFiles('$BUILD/reference', '$BUILD/out/matlab')"
    rm -rf "$BUILD/out/matlab" "$BUILD/matlab-classes"
    matlab -batch "$statement"
}

run_matlab_check() {
    local language statement="addpath('$PROJECT/toolbox', '$INTEROP/matlab', '$BUILD/matlab-classes');"
    mkdir -p "$BUILD/results"
    for language in "$@"; do
        statement+=" interop.checkLanguage('$BUILD/reference', '$BUILD/out/$language', '$language', '$BUILD/results/$language-matlab.tsv');"
    done
    matlab -batch "$statement"
}

# A misspelled name must not pass for a language that failed.
require_languages() {
    local language
    for language in "$@"; do
        case " ${LANGUAGES[*]} " in
            *" $language "*) ;;
            *)
                echo "There is no language $language, only: ${LANGUAGES[*]}" >&2
                exit 1
                ;;
        esac
    done
}

# Every language runs in a process of its own, so that set -e stops it at the
# first error without stopping the others. What an earlier run left is removed
# first: old results of a language that fails now would pass for new ones.
run_languages() {
    local language failed=""
    for language in "$@"; do
        rm -rf "$BUILD/out/$language" "$BUILD/from-matlab/$language" \
            "$BUILD/results/matlab-$language.tsv" "$BUILD/results/$language-matlab.tsv"
        "$0" one "$language" || failed="$failed $language"
    done
    if [ -n "$failed" ]; then
        echo "FAILED to set up or run, see above:$failed" >&2
        return 1
    fi
}

main() {
    [ $# -gt 0 ] || { sed -n '2,20p' "$0"; exit 1; }
    local status=0
    case $1 in
        reference) python3 "$INTEROP/build_reference.py" "$PROTOC" "$BUILD/reference" ;;
        matlab) run_matlab ;;
        matlab-check)
            shift
            require_languages "$@"
            run_matlab_check "$@"
            ;;
        all)
            "$0" reference
            "$0" matlab
            # MATLAB checks the other languages also if one of them failed.
            "$0" "${LANGUAGES[@]}" || status=1
            "$0" matlab-check "${LANGUAGES[@]}"
            [ "$status" -eq 0 ] || echo "At least one language FAILED to set up or run, see above." >&2
            ;;
        one) "setup_$2" ;;
        *)
            require_languages "$@"
            run_languages "$@" || status=1
            ;;
    esac
    return "$status"
}

main "$@"
