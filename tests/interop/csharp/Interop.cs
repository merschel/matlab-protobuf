// Interop program of Google.Protobuf for the tests of matlab-protobuf.
//
//   interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
using Google.Protobuf;
using Google.Protobuf.Reflection;
using System.Text;

var files = new[] {
    Demo.Alltypes.AlltypesReflection.Descriptor, Demo.Legacy.LegacyReflection.Descriptor,
    Demo.Modern.ModernReflection.Descriptor, Demo.Wellknown.WellknownReflection.Descriptor,
    Demo.Maps.MapsReflection.Descriptor, Demo.Presence.PresenceReflection.Descriptor,
    Demo.Edges.EdgesReflection.Descriptor, Demo.Jsonnames.JsonnamesReflection.Descriptor,
};
// The registry holds the types of the files and of their imports, for Any in JSON.
var registry = TypeRegistry.FromFiles(files);
var extensions = new ExtensionRegistry { Demo.Legacy.LegacyExtensions.Note };
var formatter = new JsonFormatter(JsonFormatter.Settings.Default.WithTypeRegistry(registry));
var jsonParser = new JsonParser(JsonParser.Settings.Default.WithTypeRegistry(registry));

IMessage Parse(string type, byte[] data, string format)
{
    var descriptor = registry.Find(type) ?? throw new ArgumentException($"unknown message {type}");
    return format == "json"
        ? jsonParser.Parse(Encoding.UTF8.GetString(data), descriptor)
        : descriptor.Parser.WithExtensionRegistry(extensions).ParseFrom(data);
}

// Writes what the action returns to the target, or the error next to it with the suffix .error.
byte[]? Write(string target, Func<byte[]> action)
{
    try
    {
        var data = action();
        File.WriteAllBytes(target, data);
        return data;
    }
    catch (Exception error)
    {
        var name = target.EndsWith(".binpb") ? target[..^6] : target;
        File.WriteAllText(name + ".error", $"{error.GetType().Name}: {error.Message}");
        return null;
    }
}

IEnumerable<string[]> ReadCases(string reference) =>
    File.ReadAllLines(Path.Combine(reference, "manifest.tsv")).Skip(1).Where(row => row.Length > 0).Select(row => row.Split('\t'));

void Encode(string reference, string output)
{
    Directory.CreateDirectory(output);
    foreach (var c in ReadCases(reference))
    {
        var (name, type, format, valid, reread) = (c[0], c[1], c[2], c[3] == "yes", c[4]);
        var data = File.ReadAllBytes(Path.Combine(reference, $"{name}.{format}"));
        var target = Path.Combine(output, name);
        if (!valid)
        {
            var verdict = "accept";
            try { Parse(type, data, format); } catch (Exception error) { verdict = $"reject {error.GetType().Name}"; }
            File.WriteAllText(target + ".verdict", verdict);
            continue;
        }
        var binary = Write(target + ".binpb", () => Parse(type, data, format).ToByteArray());
        if (binary == null) continue;
        Write(target + ".json", () => Encoding.UTF8.GetBytes(formatter.Format(Parse(type, binary, "binpb"))));
        if (reread != "-")
        {
            Write(target + ".reread.binpb", () => Parse(reread, binary, "binpb").ToByteArray());
        }
    }
}

void Check(string reference, string matlab, string output)
{
    Directory.CreateDirectory(output);
    foreach (var c in ReadCases(reference))
    {
        var (name, type, valid, reread) = (c[0], c[1], c[3] == "yes", c[4]);
        var file = Path.Combine(matlab, $"{name}.binpb");
        if (!valid || !File.Exists(file)) continue;
        var binary = File.ReadAllBytes(file);
        var target = Path.Combine(output, name);
        Write(target + ".binpb", () => Parse(type, binary, "binpb").ToByteArray());
        if (reread != "-")
        {
            Write(target + ".reread.binpb", () => Parse(reread, binary, "binpb").ToByteArray());
        }
        var text = File.ReadAllBytes(Path.Combine(matlab, $"{name}.json"));
        Write(target + ".json.binpb", () => Parse(type, text, "json").ToByteArray());
    }
}

switch (args[0])
{
    case "encode": Encode(args[1], args[2]); break;
    case "check": Check(args[1], args[2], args[3]); break;
    default: throw new ArgumentException($"unknown mode {args[0]}");
}
