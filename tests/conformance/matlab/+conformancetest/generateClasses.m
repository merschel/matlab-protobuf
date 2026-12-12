function outputFolder = generateClasses(sourceFolder, outputFolder, protoc)
    %GENERATECLASSES  Generate the classes that answer the conformance test runner.
    %
    %   outputFolder = conformancetest.generateClasses() generates the classes
    %   for conformance.proto and for the test messages of proto2, proto3 and
    %   the editions 2023 and 2026 from the sources of protobuf that
    %   tests/conformance/run.sh unpacked. It writes them into
    %   build/conformance/matlab-classes, with the runtime in the namespace
    %   protobuf_test_messages.runtime, and returns that folder, which the
    %   caller adds to the path. An older output is removed first.
    %
    %   conformancetest.generateClasses(sourceFolder, outputFolder, protoc)
    %   names the folder of the sources, the folder for the classes and the
    %   file of protoc. The defaults follow the version that
    %   tests/reference/descriptor-protoc.txt names: the sources are in
    %   build/conformance/protobuf-<version>, and protoc is
    %   build/protoc-<version>/bin/protoc.
    %
    %   See also conformancetest.respond.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        sourceFolder (1,1) string = ""
        outputFolder (1,1) string = ""
        protoc (1,1) string = ""
    end

    % This file is tests/conformance/matlab/+conformancetest/generateClasses.m.
    projectFolder = fileparts(fileparts(fileparts(fileparts(fileparts(mfilename("fullpath"))))));
    madeWith = strip(readlines(fullfile(projectFolder, "tests", "reference", "descriptor-protoc.txt")));
    version = extractAfter(madeWith(1), "libprotoc ");
    if sourceFolder == ""
        sourceFolder = fullfile(projectFolder, "build", "conformance", "protobuf-" + version);
    end
    if outputFolder == ""
        outputFolder = fullfile(projectFolder, "build", "conformance", "matlab-classes");
    end
    if protoc == ""
        protoc = fullfile(projectFolder, "build", "protoc-" + version, "bin", "protoc");
    end

    protoFiles = [
        fullfile(sourceFolder, "conformance", "conformance.proto")
        fullfile(sourceFolder, "src", "google", "protobuf", "test_messages_" + ["proto2"; "proto3"] + ".proto")
        fullfile(sourceFolder, "conformance", "test_protos", "test_messages_edition" + ["2023"; "2026"] + ".proto")
        fullfile(sourceFolder, "editions", "golden", "test_messages_" + ["proto2"; "proto3"] + "_editions.proto")
        ]';
    if isfolder(outputFolder)
        rmdir(outputFolder, "s");
    end
    % src comes first, so that the files in it have the names by which the
    % other files import them, e.g. google/protobuf/any.proto.
    protogen.generate(protoFiles, OutputFolder=outputFolder, RuntimeNamespace="protobuf_test_messages.runtime", ...
        ProtoPath=[fullfile(sourceFolder, "src"), sourceFolder], Protoc=protoc);
end
