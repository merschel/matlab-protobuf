#!/usr/bin/env bash
# fetch.sh  Download an archive and check it against its committed checksum.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# Usage:
#   tests/tools/fetch.sh URL CHECKSUMS FILE
#
# Downloads URL to FILE, unless FILE exists already, and fails if its SHA-256
# checksum is not the one that the file CHECKSUMS names for the name of FILE.
# The callers unpack and run only what passed this check, so that a replaced
# release cannot run code on the machine.
set -euo pipefail

[ $# -eq 3 ] || { sed -n '2,12p' "$0"; exit 1; }
url=$1 checksums=$2 file=$3
name=$(basename "$file")

expected=$(awk -v name="$name" '$2 == name { print $1 }' "$checksums")
if [ -z "$expected" ]; then
    echo "There is no checksum for $name in $checksums." >&2
    exit 1
fi
if [ ! -f "$file" ]; then
    curl --fail --silent --show-error --location --output "$file" "$url"
fi
# The archive is read from standard input, because sha256sum marks names with
# backslashes in its output.
if command -v sha256sum > /dev/null 2>&1; then
    actual=$(sha256sum < "$file" | cut -d ' ' -f 1)
else
    actual=$(shasum -a 256 < "$file" | cut -d ' ' -f 1)
fi
if [ "$actual" != "$expected" ]; then
    echo "The checksum of $name is $actual, expected was $expected." >&2
    exit 1
fi
