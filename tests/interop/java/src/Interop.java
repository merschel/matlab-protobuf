// Interop program of protobuf-java for the tests of matlab-protobuf.
//
//   interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import com.google.protobuf.Descriptors.Descriptor;
import com.google.protobuf.Descriptors.FileDescriptor;
import com.google.protobuf.ExtensionRegistry;
import com.google.protobuf.Message;
import com.google.protobuf.util.JsonFormat;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public final class Interop {
    private static final List<Class<?>> OUTER_CLASSES = List.of(
        demo.alltypes.Alltypes.class, demo.legacy.LegacyOuterClass.class, demo.modern.ModernOuterClass.class,
        demo.wellknown.Wellknown.class, demo.maps.MapsOuterClass.class, demo.presence.Presence.class,
        demo.edges.EdgesOuterClass.class, demo.jsonnames.JsonnamesProto.class);
    private static final Map<String, Message> PROTOTYPES = new HashMap<>();
    private static final ExtensionRegistry EXTENSIONS = ExtensionRegistry.newInstance();
    private static JsonFormat.TypeRegistry types;

    private Interop() {
    }

    private record Case(String name, String message, String format, boolean valid, String reread) {
    }

    @FunctionalInterface
    private interface Action {
        byte[] run() throws Exception;
    }

    public static void main(String[] args) throws Exception {
        JsonFormat.TypeRegistry.Builder registry = JsonFormat.TypeRegistry.newBuilder();
        for (Class<?> outer : OUTER_CLASSES) {
            FileDescriptor file = (FileDescriptor) outer.getMethod("getDescriptor").invoke(null);
            for (Descriptor descriptor : file.getMessageTypes()) {
                // add() also adds the other types of the file and of its imports.
                registry.add(descriptor);
                register(outer, descriptor);
            }
            outer.getMethod("registerAllExtensions", ExtensionRegistry.class).invoke(null, EXTENSIONS);
        }
        types = registry.build();
        Path reference = Path.of(args[1]);
        if (args[0].equals("encode")) {
            encode(reference, Path.of(args[2]));
        } else if (args[0].equals("check")) {
            check(reference, Path.of(args[2]), Path.of(args[3]));
        } else {
            throw new IllegalArgumentException("unknown mode " + args[0]);
        }
    }

    // The class of a message is the outer class of its file and the names of its enclosing messages.
    // Since edition 2024, the messages of a file are classes of its package instead.
    private static void register(Class<?> outer, Descriptor descriptor) throws Exception {
        String nested = descriptor.getFullName().substring(descriptor.getFile().getPackage().length() + 1);
        boolean isInPackage = outer == demo.jsonnames.JsonnamesProto.class;
        String prefix = isInPackage ? outer.getPackageName() + "." : outer.getName() + "$";
        Class<?> cls = Class.forName(prefix + nested.replace('.', '$'));
        PROTOTYPES.put(descriptor.getFullName(), (Message) cls.getMethod("getDefaultInstance").invoke(null));
        for (Descriptor inner : descriptor.getNestedTypes()) {
            if (!inner.getOptions().getMapEntry()) {
                register(outer, inner);
            }
        }
    }

    private static List<Case> readCases(Path reference) throws Exception {
        return Files.readAllLines(reference.resolve("manifest.tsv")).stream().skip(1).filter(row -> !row.isEmpty())
            .map(row -> row.split("\t"))
            .map(c -> new Case(c[0], c[1], c[2], c[3].equals("yes"), c[4]))
            .toList();
    }

    private static Message parse(String type, byte[] data, String format) throws Exception {
        Message prototype = PROTOTYPES.get(type);
        if (format.equals("json")) {
            Message.Builder builder = prototype.newBuilderForType();
            JsonFormat.parser().usingTypeRegistry(types).merge(new String(data, StandardCharsets.UTF_8), builder);
            return builder.build();
        }
        return prototype.getParserForType().parseFrom(data, EXTENSIONS);
    }

    // Writes what the action returns to the target, or the error next to it with the suffix .error.
    private static byte[] write(Path target, Action action) throws Exception {
        try {
            byte[] data = action.run();
            Files.write(target, data);
            return data;
        } catch (Exception error) {
            String name = target.getFileName().toString().replaceAll("\\.binpb$", "") + ".error";
            Files.writeString(target.resolveSibling(name), error.getClass().getSimpleName() + ": " + error.getMessage());
            return null;
        }
    }

    private static void encode(Path reference, Path output) throws Exception {
        Files.createDirectories(output);
        for (Case testCase : readCases(reference)) {
            byte[] data = Files.readAllBytes(reference.resolve(testCase.name + "." + testCase.format));
            if (!testCase.valid) {
                String verdict = "accept";
                try {
                    parse(testCase.message, data, testCase.format);
                } catch (Exception error) {
                    verdict = "reject " + error.getClass().getSimpleName();
                }
                Files.writeString(output.resolve(testCase.name + ".verdict"), verdict);
                continue;
            }
            byte[] binary = write(output.resolve(testCase.name + ".binpb"),
                () -> parse(testCase.message, data, testCase.format).toByteArray());
            if (binary == null) {
                continue;
            }
            write(output.resolve(testCase.name + ".json"), () -> JsonFormat.printer().usingTypeRegistry(types)
                .print(parse(testCase.message, binary, "binpb")).getBytes(StandardCharsets.UTF_8));
            if (!testCase.reread.equals("-")) {
                write(output.resolve(testCase.name + ".reread.binpb"), () -> parse(testCase.reread, binary, "binpb").toByteArray());
            }
        }
    }

    private static void check(Path reference, Path matlab, Path output) throws Exception {
        Files.createDirectories(output);
        for (Case testCase : readCases(reference)) {
            Path file = matlab.resolve(testCase.name + ".binpb");
            if (!testCase.valid || !Files.exists(file)) {
                continue;
            }
            byte[] binary = Files.readAllBytes(file);
            write(output.resolve(testCase.name + ".binpb"), () -> parse(testCase.message, binary, "binpb").toByteArray());
            if (!testCase.reread.equals("-")) {
                write(output.resolve(testCase.name + ".reread.binpb"), () -> parse(testCase.reread, binary, "binpb").toByteArray());
            }
            byte[] text = Files.readAllBytes(matlab.resolve(testCase.name + ".json"));
            write(output.resolve(testCase.name + ".json.binpb"), () -> parse(testCase.message, text, "json").toByteArray());
        }
    }
}
