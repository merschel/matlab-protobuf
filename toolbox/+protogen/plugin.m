function plugin(requestFile, responseFile)
    %PLUGIN  Answer the request that protoc sends to a code generator plugin.
    %
    %   protogen.plugin(requestFile, responseFile) reads the binary
    %   CodeGeneratorRequest in REQUESTFILE, generates the MATLAB code for it
    %   and writes the binary CodeGeneratorResponse to RESPONSEFILE. protoc
    %   then writes the files that the response holds.
    %
    %   The function is the MATLAB side of the scripts protoc-gen-matlab in
    %   toolbox/bin, which make "protoc --matlab_out=FOLDER file.proto" work.
    %   protoc talks to a plugin through standard input and output. The
    %   scripts move both through files, because MATLAB cannot read binary
    %   data from standard input.
    %
    %   The response holds what protogen.generate writes for the same files:
    %   the classes of all files of the request, including the imported ones,
    %   and the runtime functions. The files that protoc was given
    %   (file_to_generate) are the named files of protogen.generate. The registry of the runtime lists the types
    %   of one request, so all proto files of a project belong into one call
    %   of protoc.
    %
    %   The parameter of the request, given as --matlab_opt=PARAMETER or in
    %   front of the folder as --matlab_out=PARAMETER:FOLDER, is a
    %   comma-separated list of
    %     namespace=NAME          option Namespace of protogen.generate
    %     runtime_namespace=NAME  option RuntimeNamespace of protogen.generate
    %
    %   An error of the generator is not thrown but passed on in the response,
    %   so that protoc reports it. Other errors are thrown.
    %
    %   The plugin is experimental: it is not part of what a major version
    %   keeps stable, the script for Windows has never been run, and the
    %   scripts are tested on macOS only. protogen.generate is the tested way
    %   to generate code.
    %
    %   See also protogen.generate.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        requestFile (1,1) string
        responseFile (1,1) string
    end

    import protogen.internal.readBytes
    import protogen.internal.supportedEditions
    import protogen.internal.writeBytes
    import protogen.runtime.encodeVarints
    import protogen.runtime.writeDelimited
    import protogen.runtime.writeScalar

    request = readBytes(requestFile);
    % Fields 2 to 4 of the response: supported_features with the bits of proto3
    % optional (1) and editions (2), then minimum_edition and maximum_edition
    % with the numbers of proto2 (998) and of the newest supported edition in
    % google.protobuf.Edition.
    header = [uint8(16), encodeVarints(uint64(3)), uint8(24), encodeVarints(uint64(998)), ...
        uint8(32), encodeVarints(uint64(max(supportedEditions())))];
    try
        [names, contents] = generateFiles(request);
        nFiles = numel(names);
        parts = cell(1, nFiles);
        for idxFile = 1:nFiles
            % Field 15 is a File with its name as field 1 and its content as field 15.
            parts{idxFile} = writeDelimited(uint8(122), [writeScalar(uint8(10), names(idxFile), "string"), ...
                writeDelimited(uint8(122), contents{idxFile})]);
        end
        response = [header, parts{:}];
    catch exception
        if ~startsWith(exception.identifier, ["protogen:", "protobuf:"])
            rethrow(exception);
        end
        % Field 1 is the error text; protoc ignores the files of such a response.
        response = [writeScalar(uint8(10), exception.message, "string"), header];
    end

    writeBytes(responseFile, response);
end

function [names, contents] = generateFiles(request)
    %GENERATEFILES  Names and contents of the files for a CodeGeneratorRequest.
    %   NAMES is a string column of file names relative to the output folder,
    %   with forward slashes. CONTENTS is a cell column of uint8 rows.

    arguments
        request (1,:) uint8
    end

    import protogen.generate
    import protogen.internal.readBytes
    import protogen.internal.writeBytes
    import protogen.runtime.readScalar
    import protogen.runtime.splitFields
    import protogen.runtime.writeDelimited

    [numbers, wireTypes, idxStarts, idxEnds] = splitFields(request);

    % Field 15 of the request holds the proto files and their imports in the
    % order of a descriptor set, which holds them as field 1.
    idxProtoFiles = find(numbers == 15 & wireTypes == 2);
    parts = cell(1, numel(idxProtoFiles));
    for idxPart = 1:numel(idxProtoFiles)
        idxField = idxProtoFiles(idxPart);
        parts{idxPart} = writeDelimited(uint8(10), request(idxStarts(idxField):idxEnds(idxField)));
    end
    descriptorSet = [zeros(1, 0, "uint8"), parts{:}];

    parameter = "";
    idxParameter = find(numbers == 2 & wireTypes == 2, 1, "last");
    if ~isempty(idxParameter)
        parameter = readScalar("", request, idxStarts(idxParameter), idxEnds(idxParameter), 2, "string");
    end
    [namespace, runtimeNamespace] = parseParameter(parameter);
    % Field 1, file_to_generate, names the files that protoc was given.
    idxNamed = find(numbers == 1 & wireTypes == 2);
    namedFiles = strings(1, numel(idxNamed));
    for idxFile = 1:numel(idxNamed)
        idxField = idxNamed(idxFile);
        namedFiles(idxFile) = readScalar("", request, idxStarts(idxField), idxEnds(idxField), 2, "string");
    end

    workFolder = string(tempname);
    mkdir(workFolder);
    removeFolder = onCleanup(@() rmdir(workFolder, "s"));
    descriptorFile = fullfile(workFolder, "request.binpb");
    writeBytes(descriptorFile, descriptorSet);
    outputFolder = fullfile(workFolder, "output");

    writtenFiles = generate(namedFiles, DescriptorSet=descriptorFile, OutputFolder=outputFolder, ...
        Namespace=namespace, RuntimeNamespace=runtimeNamespace);

    names = replace(extractAfter(writtenFiles, strlength(outputFolder) + 1), filesep, "/");
    contents = cell(numel(writtenFiles), 1);
    for idxFile = 1:numel(writtenFiles)
        contents{idxFile} = readBytes(writtenFiles(idxFile));
    end
end

function [namespace, runtimeNamespace] = parseParameter(parameter)
    %PARSEPARAMETER  Options in the parameter of a CodeGeneratorRequest.
    %   PARAMETER is a comma-separated list of key=value. An option that is
    %   not named is "".

    arguments
        parameter (1,1) string
    end

    namespace = "";
    runtimeNamespace = "";
    entries = strip(split(parameter, ","));
    for entry = entries(entries ~= "")'
        tokens = regexp(entry, "^([^=]+)=(.*)$", "tokens", "once");
        if isempty(tokens)
            error("protogen:generate:invalidParameter", ...
                "The parameter %s is not of the form key=value.", entry);
        end
        if tokens(1) == "namespace"
            namespace = tokens(2);
        elseif tokens(1) == "runtime_namespace"
            runtimeNamespace = tokens(2);
        else
            error("protogen:generate:invalidParameter", ...
                "The parameter %s is not known. Known are namespace and runtime_namespace.", tokens(1));
        end
    end
end
