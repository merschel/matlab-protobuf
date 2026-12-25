// Interop program of protobuf-kotlin for the tests of matlab-protobuf.
//
//   interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import com.google.protobuf.Descriptors.Descriptor
import com.google.protobuf.Descriptors.FileDescriptor
import com.google.protobuf.ExtensionRegistry
import com.google.protobuf.Message
import com.google.protobuf.util.JsonFormat
import java.nio.file.Files
import java.nio.file.Path
import kotlin.io.path.exists
import kotlin.io.path.readBytes
import kotlin.io.path.writeBytes
import kotlin.io.path.writeText

private val outerClasses = listOf(
    demo.alltypes.Alltypes::class.java, demo.legacy.LegacyOuterClass::class.java, demo.modern.ModernOuterClass::class.java,
    demo.wellknown.Wellknown::class.java, demo.maps.MapsOuterClass::class.java, demo.presence.Presence::class.java,
    demo.edges.EdgesOuterClass::class.java, demo.jsonnames.JsonnamesProto::class.java,
)
private val prototypes = HashMap<String, Message>()
private val extensions: ExtensionRegistry = ExtensionRegistry.newInstance()
private lateinit var types: JsonFormat.TypeRegistry

private data class Case(val name: String, val message: String, val format: String, val valid: Boolean, val reread: String)

// The class of a message is the outer class of its file and the names of its enclosing messages.
private fun register(outer: Class<*>, descriptor: Descriptor) {
    val nested = descriptor.fullName.substring(descriptor.file.`package`.length + 1)
    // Since edition 2024, the messages of a file are classes of its package, not of its outer class.
    val isInPackage = outer == demo.jsonnames.JsonnamesProto::class.java
    val prefix = if (isInPackage) outer.packageName + "." else outer.name + "$"
    val cls = Class.forName(prefix + nested.replace('.', '$'))
    prototypes[descriptor.fullName] = cls.getMethod("getDefaultInstance").invoke(null) as Message
    descriptor.nestedTypes.filter { !it.options.mapEntry }.forEach { register(outer, it) }
}

private fun readCases(reference: Path): List<Case> =
    Files.readAllLines(reference.resolve("manifest.tsv")).drop(1).filter { it.isNotEmpty() }
        .map { it.split("\t") }
        .map { Case(it[0], it[1], it[2], it[3] == "yes", it[4]) }

private fun parse(type: String, data: ByteArray, format: String): Message {
    val prototype = prototypes.getValue(type)
    if (format == "json") {
        val builder = prototype.newBuilderForType()
        JsonFormat.parser().usingTypeRegistry(types).merge(data.toString(Charsets.UTF_8), builder)
        return builder.build()
    }
    return prototype.parserForType.parseFrom(data, extensions)
}

// Writes what the action returns to the target, or the error next to it with the suffix .error.
private fun write(target: Path, action: () -> ByteArray): ByteArray? =
    try {
        action().also { target.writeBytes(it) }
    } catch (error: Exception) {
        target.resolveSibling(target.fileName.toString().removeSuffix(".binpb") + ".error")
            .writeText("${error.javaClass.simpleName}: ${error.message}")
        null
    }

private fun encode(reference: Path, output: Path) {
    Files.createDirectories(output)
    for (case in readCases(reference)) {
        val data = reference.resolve("${case.name}.${case.format}").readBytes()
        if (!case.valid) {
            val verdict = try {
                parse(case.message, data, case.format)
                "accept"
            } catch (error: Exception) {
                "reject ${error.javaClass.simpleName}"
            }
            output.resolve("${case.name}.verdict").writeText(verdict)
            continue
        }
        val binary = write(output.resolve("${case.name}.binpb")) { parse(case.message, data, case.format).toByteArray() }
            ?: continue
        write(output.resolve("${case.name}.json")) {
            JsonFormat.printer().usingTypeRegistry(types).print(parse(case.message, binary, "binpb")).toByteArray()
        }
        if (case.reread != "-") {
            write(output.resolve("${case.name}.reread.binpb")) { parse(case.reread, binary, "binpb").toByteArray() }
        }
    }
}

private fun check(reference: Path, matlab: Path, output: Path) {
    Files.createDirectories(output)
    for (case in readCases(reference)) {
        val file = matlab.resolve("${case.name}.binpb")
        if (!case.valid || !file.exists()) continue
        val binary = file.readBytes()
        write(output.resolve("${case.name}.binpb")) { parse(case.message, binary, "binpb").toByteArray() }
        if (case.reread != "-") {
            write(output.resolve("${case.name}.reread.binpb")) { parse(case.reread, binary, "binpb").toByteArray() }
        }
        val text = matlab.resolve("${case.name}.json").readBytes()
        write(output.resolve("${case.name}.json.binpb")) { parse(case.message, text, "json").toByteArray() }
    }
}

fun main(args: Array<String>) {
    val registry = JsonFormat.TypeRegistry.newBuilder()
    for (outer in outerClasses) {
        val file = outer.getMethod("getDescriptor").invoke(null) as FileDescriptor
        for (descriptor in file.messageTypes) {
            // add() also adds the other types of the file and of its imports.
            registry.add(descriptor)
            register(outer, descriptor)
        }
        outer.getMethod("registerAllExtensions", ExtensionRegistry::class.java).invoke(null, extensions)
    }
    types = registry.build()
    // The Kotlin DSL that protoc generated, to show that it compiles and builds the same messages.
    require(demo.edges.older { id = 1 } == demo.edges.EdgesOuterClass.Older.newBuilder().setId(1).build())
    when (args[0]) {
        "encode" -> encode(Path.of(args[1]), Path.of(args[2]))
        "check" -> check(Path.of(args[1]), Path.of(args[2]), Path.of(args[3]))
        else -> throw IllegalArgumentException("unknown mode ${args[0]}")
    }
}
