// Interop program of protobuf-es (@bufbuild/protobuf) for the tests of matlab-protobuf.
//
//   node dist/interop.js encode REFERENCE_FOLDER OUTPUT_FOLDER
//   node dist/interop.js check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { join } from "node:path";
import { createRegistry, fromBinary, toBinary, fromJsonString, toJsonString } from "@bufbuild/protobuf";
import type { DescMessage } from "@bufbuild/protobuf";
import { file_alltypes } from "./gen/alltypes_pb.js";
import { file_legacy } from "./gen/legacy_pb.js";
import { file_modern } from "./gen/modern_pb.js";
import { file_wellknown } from "./gen/wellknown_pb.js";
import { file_maps } from "./gen/maps_pb.js";
import { file_presence } from "./gen/presence_pb.js";
import { file_edges } from "./gen/edges_pb.js";
import { file_jsonnames } from "./gen/jsonnames_pb.js";
import {
  file_google_protobuf_any, file_google_protobuf_duration, file_google_protobuf_empty, file_google_protobuf_field_mask,
  file_google_protobuf_struct, file_google_protobuf_timestamp, file_google_protobuf_wrappers,
} from "@bufbuild/protobuf/wkt";

// The well-known types are needed for google.protobuf.Any in JSON.
const registry = createRegistry(file_alltypes, file_legacy, file_modern, file_wellknown, file_maps, file_presence, file_edges, file_jsonnames,
  file_google_protobuf_any, file_google_protobuf_duration, file_google_protobuf_empty, file_google_protobuf_field_mask,
  file_google_protobuf_struct, file_google_protobuf_timestamp, file_google_protobuf_wrappers);

interface Case { name: string; message: string; format: string; valid: string; reread: string }

function readCases(reference: string): Case[] {
  const rows = readFileSync(join(reference, "manifest.tsv"), "utf8").split("\n").slice(1).filter((row) => row);
  return rows.map((row) => {
    const [name, message, format, valid, reread] = row.split("\t");
    return { name, message, format, valid, reread };
  });
}

function schemaOf(name: string): DescMessage {
  const schema = registry.getMessage(name);
  if (!schema) throw new Error(`unknown message ${name}`);
  return schema;
}

function parse(schema: DescMessage, data: Uint8Array, format: string) {
  return format === "json"
    ? fromJsonString(schema, new TextDecoder("utf-8", { fatal: true }).decode(data), { registry })
    : fromBinary(schema, data);
}

// Writes what action returns to target, or the error next to it with the suffix .error.
function write(target: string, action: () => Uint8Array): Uint8Array | undefined {
  try {
    const data = action();
    writeFileSync(target, data);
    return data;
  } catch (error) {
    writeFileSync(target.replace(/\.binpb$/, "") + ".error", String(error));
    return undefined;
  }
}

function encode(reference: string, output: string) {
  mkdirSync(output, { recursive: true });
  for (const testCase of readCases(reference)) {
    const schema = schemaOf(testCase.message);
    const data = readFileSync(join(reference, `${testCase.name}.${testCase.format}`));
    const target = join(output, testCase.name);
    if (testCase.valid !== "yes") {
      let verdict = "accept";
      try {
        parse(schema, data, testCase.format);
      } catch (error) {
        verdict = `reject ${(error as Error).name}`;
      }
      writeFileSync(`${target}.verdict`, verdict);
      continue;
    }
    const binary = write(`${target}.binpb`, () => toBinary(schema, parse(schema, data, testCase.format)));
    if (!binary) continue;
    write(`${target}.json`, () => new TextEncoder().encode(toJsonString(schema, fromBinary(schema, binary), { registry })));
    if (testCase.reread !== "-") {
      const reread = schemaOf(testCase.reread);
      write(`${target}.reread.binpb`, () => toBinary(reread, fromBinary(reread, binary)));
    }
  }
}

function check(reference: string, matlab: string, output: string) {
  mkdirSync(output, { recursive: true });
  for (const testCase of readCases(reference)) {
    const file = join(matlab, `${testCase.name}.binpb`);
    if (testCase.valid !== "yes" || !existsSync(file)) continue;
    const schema = schemaOf(testCase.message);
    const binary = readFileSync(file);
    const target = join(output, testCase.name);
    write(`${target}.binpb`, () => toBinary(schema, fromBinary(schema, binary)));
    if (testCase.reread !== "-") {
      const reread = schemaOf(testCase.reread);
      write(`${target}.reread.binpb`, () => toBinary(reread, fromBinary(reread, binary)));
    }
    const text = readFileSync(join(matlab, `${testCase.name}.json`));
    write(`${target}.json.binpb`, () => toBinary(schema, parse(schema, text, "json")));
  }
}

const [mode, reference, folder, output] = process.argv.slice(2);
if (mode === "encode") encode(reference, folder);
else if (mode === "check") check(reference, folder, output);
else throw new Error(`unknown mode ${mode}`);
