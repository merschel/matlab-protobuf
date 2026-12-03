#!/usr/bin/env python3
"""Stand-in for MATLAB as the test program of the conformance test runner.

    testee.py record REQUEST_FILE
    testee.py replay REQUEST_FILE RESPONSE_FILE

Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

The runner of the conformance tests of protobuf starts a test program and
talks to it through its standard input and output: it writes a
ConformanceRequest, preceded by its length as four bytes in little-endian
order, and reads a ConformanceResponse in the same form. MATLAB cannot read
bytes from its standard input, so the tests run in three steps (see README.md):

1. The runner runs with "record". Every request is appended to REQUEST_FILE
   and answered with "skipped".
2. MATLAB answers all requests of REQUEST_FILE at once and writes
   RESPONSE_FILE, see conformancetest.respond.
3. The runner runs with "replay". Every request gets the response that MATLAB
   gave to the same bytes.

The requests do not depend on earlier responses, so the runner sends the same
ones in both runs. Both files hold their messages one after the other, each
preceded by its length like on the pipe. The few bytes of a response that this
program builds itself need no protobuf library.
"""

import struct
import sys

# Fields of ConformanceResponse that hold a text.
RUNTIME_ERROR = 2
SKIPPED = 5


def read_message(stream):
    """Next message of a stream, None at its end."""
    header = stream.read(4)
    if len(header) == 0:
        return None
    if len(header) != 4:
        raise IOError("The stream ends within the length of a message.")
    (length,) = struct.unpack("<I", header)
    message = stream.read(length)
    if len(message) != length:
        raise IOError("The stream ends within a message.")
    return message


def write_message(stream, message):
    stream.write(struct.pack("<I", len(message)))
    stream.write(message)
    stream.flush()


def read_messages(filename):
    messages = []
    with open(filename, "rb") as stream:
        while (message := read_message(stream)) is not None:
            messages.append(message)
    return messages


def text_response(field_number, text):
    """ConformanceResponse with one text field: tag, length as varint, text."""
    data = text.encode("utf-8")
    length = bytearray()
    remaining = len(data)
    while remaining >= 128:
        length.append(remaining % 128 + 128)
        remaining //= 128
    length.append(remaining)
    return bytes([field_number * 8 + 2]) + bytes(length) + data


def record(request_file):
    # Appended, because the runner starts this program once per test suite.
    with open(request_file, "ab") as recorded:
        while (request := read_message(sys.stdin.buffer)) is not None:
            write_message(recorded, request)
            write_message(sys.stdout.buffer, text_response(SKIPPED, "recorded for MATLAB"))


def replay(request_file, response_file):
    requests = read_messages(request_file)
    responses = read_messages(response_file)
    if len(requests) != len(responses):
        raise IOError(f"{len(requests)} requests, but {len(responses)} responses.")
    answers = dict(zip(requests, responses))
    while (request := read_message(sys.stdin.buffer)) is not None:
        response = answers.get(request)
        if response is None:
            response = text_response(RUNTIME_ERROR, "MATLAB was not given this request; record again.")
        write_message(sys.stdout.buffer, response)


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "record":
        record(sys.argv[2])
    elif len(sys.argv) == 4 and sys.argv[1] == "replay":
        replay(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
