// Interop program of protobufjs for the tests of matlab-protobuf.
//
//   node interop.js encode REFERENCE_FOLDER OUTPUT_FOLDER
//   node interop.js check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// protobufjs reads the .proto files at run time with its own parser; the
// environment variable PROTO_PATH lists the folders, separated by ":". It
// has no JSON mapping of protocol buffers, so this program writes no JSON.
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { join } from "node:path";
import protobuf from "protobufjs";

const folders = process.env.PROTO_PATH.split(":");
const root = new protobuf.Root();
root.resolvePath = (_origin, target) => {
  for (const folder of folders) {
    if (existsSync(join(folder, target))) return join(folder, target);
  }
  return target;
};
root.loadSync(["alltypes.proto", "legacy.proto", "modern.proto", "wellknown.proto", "maps.proto", "presence.proto", "edges.proto"]);
root.resolveAll();

function readCases(reference) {
  const rows = readFileSync(join(reference, "manifest.tsv"), "utf8").split("\n").slice(1).filter((row) => row);
  return rows.map((row) => {
    const [name, message, format, valid, reread] = row.split("\t");
    return { name, message, format, valid, reread };
  });
}

// Read and write again with the library: decode, then encode.
function again(type, data) {
  return type.encode(type.decode(data)).finish();
}

function write(target, action) {
  try {
    const data = action();
    writeFileSync(target, data);
    return data;
  } catch (error) {
    writeFileSync(target.replace(/\.binpb$/, "") + ".error", String(error));
    return undefined;
  }
}

function encode(reference, output) {
  mkdirSync(output, { recursive: true });
  for (const testCase of readCases(reference)) {
    const target = join(output, testCase.name);
    // null for a type of a file that protobufjs does not read, see above.
    const type = root.lookup(testCase.message);
    if (testCase.format === "json") {
      if (testCase.valid === "yes") writeFileSync(`${target}.error`, "protobufjs has no JSON mapping of protocol buffers");
      continue;
    }
    if (!type) {
      writeFileSync(`${target}.error`, `protobufjs knows no type ${testCase.message}`);
      continue;
    }
    const data = readFileSync(join(reference, `${testCase.name}.binpb`));
    if (testCase.valid !== "yes") {
      let verdict = "accept";
      try {
        type.decode(data);
      } catch (error) {
        verdict = `reject ${error.name}`;
      }
      writeFileSync(`${target}.verdict`, verdict);
      continue;
    }
    const binary = write(`${target}.binpb`, () => again(type, data));
    if (binary && testCase.reread !== "-") {
      const reread = root.lookupType(testCase.reread);
      write(`${target}.reread.binpb`, () => again(reread, binary));
    }
  }
}

function check(reference, matlab, output) {
  mkdirSync(output, { recursive: true });
  for (const testCase of readCases(reference)) {
    const file = join(matlab, `${testCase.name}.binpb`);
    if (testCase.valid !== "yes" || !existsSync(file)) continue;
    const binary = readFileSync(file);
    const target = join(output, testCase.name);
    write(`${target}.binpb`, () => again(root.lookupType(testCase.message), binary));
    if (testCase.reread !== "-") {
      write(`${target}.reread.binpb`, () => again(root.lookupType(testCase.reread), binary));
    }
  }
}

const [mode, reference, folder, output] = process.argv.slice(2);
if (mode === "encode") encode(reference, folder);
else if (mode === "check") check(reference, folder, output);
else throw new Error(`unknown mode ${mode}`);
