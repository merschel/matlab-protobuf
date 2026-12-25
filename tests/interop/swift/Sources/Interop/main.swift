// Interop program of swift-protobuf for the tests of matlab-protobuf.
//
//   Interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   Interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import Foundation
import SwiftProtobuf

let messageTypes: [any SwiftProtobuf.Message.Type] = [
    Demo_Alltypes_AllTypes.self, Demo_Legacy_Legacy.self, Demo_Legacy_NewerLegacy.self, Demo_Modern_Modern.self,
    Demo_Wellknown_WellKnown.self, Demo_Maps_Maps.self, Demo_Presence_Blobs.self, Demo_Presence_Texts.self,
    Demo_Edges_Edges.self, Demo_Edges_Older.self, Demo_Edges_Newer.self, Demo_Jsonnames_Report.self,
]
let typesByName = Dictionary(uniqueKeysWithValues: messageTypes.map { ($0.protoMessageName, $0) })
let extensions: SwiftProtobuf.SimpleExtensionMap = Demo_Legacy_Legacy_Extensions

struct Case {
    let name, message, format, reread: String
    let valid: Bool
}

struct Failure: Error, CustomStringConvertible {
    let description: String
}

func readCases(_ reference: URL) throws -> [Case] {
    let text = try String(contentsOf: reference.appendingPathComponent("manifest.tsv"), encoding: .utf8)
    return text.split(separator: "\n").dropFirst().map { row in
        let c = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        return Case(name: c[0], message: c[1], format: c[2], reread: c[4], valid: c[3] == "yes")
    }
}

func parse(_ type: String, _ data: Data, _ format: String) throws -> any SwiftProtobuf.Message {
    guard let messageType = typesByName[type] else { throw Failure(description: "unknown message \(type)") }
    if format == "json" {
        return try messageType.init(jsonUTF8Data: data, extensions: extensions)
    }
    return try messageType.init(serializedBytes: data, extensions: extensions)
}

func binary(_ message: any SwiftProtobuf.Message) throws -> Data {
    try message.serializedBytes()
}

// Writes what the action returns to the target, or the error next to it with the suffix .error.
@discardableResult
func write(_ target: URL, _ action: () throws -> Data) -> Data? {
    do {
        let data = try action()
        try data.write(to: target)
        return data
    } catch {
        let name = target.lastPathComponent.replacingOccurrences(of: ".binpb", with: "") + ".error"
        try? "\(error)".write(to: target.deletingLastPathComponent().appendingPathComponent(name), atomically: true, encoding: .utf8)
        return nil
    }
}

func encode(_ reference: URL, _ output: URL) throws {
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for c in try readCases(reference) {
        let data = try Data(contentsOf: reference.appendingPathComponent("\(c.name).\(c.format)"))
        let target = output.appendingPathComponent(c.name)
        if !c.valid {
            var verdict = "accept"
            do { _ = try parse(c.message, data, c.format) } catch { verdict = "reject" }
            try verdict.write(to: target.appendingPathExtension("verdict"), atomically: true, encoding: .utf8)
            continue
        }
        guard let encoded = write(target.appendingPathExtension("binpb"), { try binary(parse(c.message, data, c.format)) }) else {
            continue
        }
        write(target.appendingPathExtension("json")) { try parse(c.message, encoded, "binpb").jsonUTF8Data() }
        if c.reread != "-" {
            write(output.appendingPathComponent("\(c.name).reread.binpb")) { try binary(parse(c.reread, encoded, "binpb")) }
        }
    }
}

func check(_ reference: URL, _ matlab: URL, _ output: URL) throws {
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for c in try readCases(reference) {
        let file = matlab.appendingPathComponent("\(c.name).binpb")
        guard c.valid, let encoded = try? Data(contentsOf: file) else { continue }
        write(output.appendingPathComponent("\(c.name).binpb")) { try binary(parse(c.message, encoded, "binpb")) }
        if c.reread != "-" {
            write(output.appendingPathComponent("\(c.name).reread.binpb")) { try binary(parse(c.reread, encoded, "binpb")) }
        }
        let text = try Data(contentsOf: matlab.appendingPathComponent("\(c.name).json"))
        write(output.appendingPathComponent("\(c.name).json.binpb")) { try binary(parse(c.message, text, "json")) }
    }
}

// Any in JSON needs the types that it may hold.
Google_Protobuf_Any.register(messageType: Demo_Wellknown_Item.self)
let args = CommandLine.arguments
switch args[1] {
case "encode": try encode(URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3]))
case "check": try check(URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3]), URL(fileURLWithPath: args[4]))
default: throw Failure(description: "unknown mode \(args[1])")
}
