function collections = corpora(buildFolder, protoc)
    %CORPORA  The collections of public proto files that the generator is tried with.
    %
    %   collections = schematest.corpora() returns a struct array with one
    %   element per collection that tests/schemas/run.sh unpacked below
    %   build/schemas:
    %
    %     protobuf       the files that ship with protobuf, with its unit tests:
    %                    proto2, proto3 and editions, groups, extensions,
    %                    custom options and names of every kind
    %     opentelemetry  the protocol of OpenTelemetry, proto3 with services
    %     googleapis     the common types of the Google APIs and the APIs of a
    %                    number of services, proto3 with many imports
    %
    %   An element has the fields name, protoPath, protoFiles (names relative
    %   to the first folder of protoPath), outputFolder and protoc, as
    %   schematest.checkCorpus takes them. The output folders are created, so
    %   that the caller can put them on the path.
    %
    %   collections = schematest.corpora(buildFolder, protoc) names the folder
    %   with the unpacked sources and the file of protoc. The defaults are
    %   build/schemas and the protoc that tests/reference/descriptor-protoc.txt
    %   names, in build/protoc-<version>/bin.
    %
    %   See also schematest.run, schematest.checkCorpus.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        buildFolder (1,1) string = ""
        protoc (1,1) string = ""
    end

    % This file is tests/schemas/matlab/+schematest/corpora.m.
    projectFolder = fileparts(fileparts(fileparts(fileparts(fileparts(mfilename("fullpath"))))));
    if buildFolder == ""
        buildFolder = fullfile(projectFolder, "build", "schemas");
    end
    if protoc == ""
        madeWith = strip(readlines(fullfile(projectFolder, "tests", "reference", "descriptor-protoc.txt")));
        protoc = fullfile(projectFolder, "build", "protoc-" + extractAfter(madeWith(1), "libprotoc "), "bin", "protoc");
    end

    protobufFolder = fullfile(unpackedFolder(buildFolder, "protobuf-*"), "src");
    telemetryFolder = unpackedFolder(buildFolder, "opentelemetry-proto-*");
    googleFolder = unpackedFolder(buildFolder, "googleapis-*");
    googleParts = ["google/api", "google/type", "google/rpc", "google/longrunning", "google/iam/v1", ...
        "google/logging/v2", "google/pubsub/v1", "google/storage/v2", "google/firestore/v1", "google/spanner/v1", ...
        "google/bigtable/v2", "google/cloud/kms/v1", "google/monitoring/v3", "google/datastore/v1", ...
        "google/cloud/vision/v1"];

    names = ["protobuf", "opentelemetry", "googleapis"];
    % The files of googleapis import those of protobuf by google/protobuf/....
    protoPaths = {protobufFolder, [telemetryFolder, protobufFolder], [googleFolder, protobufFolder]};
    protoFiles = {protoFilesIn(protobufFolder, "google/protobuf", false), ...
        protoFilesIn(telemetryFolder, "opentelemetry", true), ...
        protoFilesIn(googleFolder, googleParts, false)};
    collections = struct("name", cell(numel(names), 1), "protoPath", [], "protoFiles", [], "outputFolder", [], ...
        "protoc", protoc);
    for idxCollection = 1:numel(names)
        collections(idxCollection).name = names(idxCollection);
        collections(idxCollection).protoPath = protoPaths{idxCollection};
        collections(idxCollection).protoFiles = protoFiles{idxCollection};
        collections(idxCollection).outputFolder = fullfile(buildFolder, "generated", names(idxCollection));
        if ~isfolder(collections(idxCollection).outputFolder)
            mkdir(collections(idxCollection).outputFolder);
        end
    end
end

function folder = unpackedFolder(buildFolder, pattern)
    %UNPACKEDFOLDER  The folder below BUILDFOLDER whose name fits PATTERN.

    arguments
        buildFolder (1,1) string
        pattern (1,1) string
    end

    listing = dir(fullfile(buildFolder, pattern));
    listing = listing([listing.isdir]);
    if isempty(listing)
        error("schematest:corpora:missingSources", ...
            "%s holds no folder %s. Run tests/schemas/run.sh sources first.", buildFolder, pattern);
    end
    folder = string(fullfile(listing(end).folder, listing(end).name));
end

function protoFiles = protoFilesIn(rootFolder, parts, isRecursive)
    %PROTOFILESIN  Sorted proto files in folders below a root, relative to it with forward slashes.

    arguments
        rootFolder (1,1) string
        parts (1,:) string
        isRecursive (1,1) logical
    end

    found = cell(1, numel(parts));
    for idxPart = 1:numel(parts)
        if isRecursive
            listing = dir(fullfile(rootFolder, parts(idxPart), "**", "*.proto"));
        else
            listing = dir(fullfile(rootFolder, parts(idxPart), "*.proto"));
        end
        files = strings(1, numel(listing));
        for idxFile = 1:numel(listing)
            files(idxFile) = fullfile(listing(idxFile).folder, listing(idxFile).name);
        end
        found{idxPart} = sort(replace(extractAfter(files, strlength(rootFolder) + 1), filesep, "/"));
    end
    protoFiles = [found{:}];
end
