function writtenFiles = generate(protoFiles, opts)
    %GENERATE  Generate MATLAB code from proto files.
    %
    %   protogen.generate(protoFiles) translates the proto files PROTOFILES
    %   and the files they import. It writes one MATLAB class per message and
    %   per enum into the current folder, in namespace folders that follow the
    %   proto package, e.g. +com/+example/Person.m for the message Person of
    %   the package com.example. A type that is nested in Person keeps its
    %   name: Person.Address is the class com.example.Person.Address in
    %   +com/+example/+Person/Address.m.
    %
    %   A message is a struct. Its class has the static methods
    %     new()              message with all fields at their default value
    %     decode(bytes)      read the message from its binary encoding
    %     encode(message)    write the message in its binary encoding
    %     toJson(message)    write the message in the protobuf JSON format
    %     fromJson(text)     read the message from the protobuf JSON format
    %     get(message, name)  value of a field, or its default value if the
    %                        field is not set
    %     withDefaults(message)  fill the fields that are not set with the
    %                        default values of the schema
    %     schema()           description of the message and its fields
    %   The class of an enum converts between numbers and names with toName,
    %   fromName and values; jsonNames lists the names that differ in JSON.
    %   The class of a service lists its methods with rpcs; it does not
    %   implement a transport.
    %
    %   protogen.generate(___, Name=Value) sets options:
    %     OutputFolder   folder that receives the namespace folders (default ".")
    %     Namespace      MATLAB namespace that replaces the package of
    %                    PROTOFILES, e.g. "myapp.pb", in every file that has
    %                    this package; files with another package keep
    %                    theirs. PROTOFILES must then share one package.
    %     ProtoPath      folders in which protoc searches for imports (default:
    %                    the folders of PROTOFILES)
    %     Protoc         file of protoc, or its name on the system path
    %                    (default: found automatically)
    %     DescriptorSet  file written by protoc --include_imports
    %                    --descriptor_set_out; if given, protoc is not needed.
    %                    PROTOFILES then names files of the set as protoc
    %                    named them, e.g. "person.proto" (default: the last
    %                    file of the set, the last one that protoc was given)
    %     RuntimeNamespace  namespace that receives the runtime functions
    %                    (default: the namespace of the last of PROTOFILES
    %                    + ".runtime")
    %
    %   writtenFiles = protogen.generate(___) returns the names of the written
    %   files as string column.
    %
    %   The generated code only needs the runtime functions that are written
    %   next to it into the namespace <Namespace>.runtime. It is plain MATLAB
    %   code without dependencies, so the output folder can be passed on as is.
    %
    %   proto2, proto3 and the editions 2023, 2024 and 2026 are supported. Not
    %   supported: extensions (they are kept as unknown fields) and transports
    %   for services such as gRPC.
    %
    %   What protoc reports although it succeeds, e.g. an import that is not
    %   used, is shown as the warning protogen:protoc:warning.
    %
    %   The files that protoc ships, e.g. "google/protobuf/descriptor.proto",
    %   can be named without a path.
    %
    %   protoc can also call the generator as a plugin, as in
    %   "protoc --matlab_out=generated person.proto", see protogen.plugin.
    %   The plugin is experimental.
    %
    %   Example
    %     protogen.generate("person.proto", OutputFolder="generated");
    %     addpath("generated")
    %     person = com.example.Person.new();
    %     person.name = "Ada";
    %     bytes = com.example.Person.encode(person);
    %     person = com.example.Person.decode(bytes);

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        protoFiles (1,:) string = string.empty
        opts.OutputFolder (1,1) string = "."
        opts.Namespace (1,1) string = ""
        opts.ProtoPath (1,:) string = string.empty
        opts.Protoc (1,1) string = ""
        opts.DescriptorSet (1,1) string = ""
        opts.RuntimeNamespace (1,1) string = ""
    end

    import protogen.internal.collectTypes
    import protogen.internal.emitEnum
    import protogen.internal.emitMessage
    import protogen.internal.emitRegistry
    import protogen.internal.emitService
    import protogen.internal.readBytes
    import protogen.internal.readDescriptorSet
    import protogen.internal.validateNames
    import protogen.internal.valueOr

    if opts.DescriptorSet ~= ""
        descriptorBytes = readBytes(opts.DescriptorSet);
    else
        descriptorBytes = runProtoc(protoFiles, opts.ProtoPath, opts.Protoc);
    end
    files = readDescriptorSet(descriptorBytes);
    if isempty(files)
        error("protogen:generate:noFiles", "The descriptor set holds no proto file.");
    end

    % The option Namespace and the default of RuntimeNamespace refer to the
    % files that were named, not to the files that these import.
    idxNamed = findNamedFiles(files, protoFiles);
    namedPackages = strings(1, numel(idxNamed));
    for idxFile = 1:numel(idxNamed)
        namedPackages(idxFile) = valueOr(files(idxNamed(idxFile)), "package", "");
    end
    if opts.Namespace ~= "" && numel(unique(namedPackages)) > 1
        error("protogen:generate:ambiguousNamespace", ...
            "The option Namespace replaces one package, but the named files have the packages %s. " ...
            + "Generate them without the option or in one call per package.", join(unique(namedPackages), ", "));
    end
    types = collectTypes(files, opts.Namespace, namedPackages(end));
    mainNamespace = opts.Namespace;
    if mainNamespace == ""
        mainNamespace = namedPackages(end);
    end
    runtimeNamespace = opts.RuntimeNamespace;
    if runtimeNamespace == ""
        runtimeNamespace = mainNamespace + ".runtime";
    end
    validateNames(types, runtimeNamespace);

    % All code is created before the first file is written, so that an error
    % in one type does not leave an output folder that only looks complete.
    nTypes = numel(types);
    sources = cell(nTypes, 1);
    for idxType = 1:nTypes
        type = types(idxType);
        if type.kind == "message"
            sources{idxType} = emitMessage(type, types, runtimeNamespace);
        elseif type.kind == "enum"
            sources{idxType} = emitEnum(type);
        else
            sources{idxType} = emitService(type, types);
        end
    end
    registry = emitRegistry(types, runtimeNamespace);

    % The generator's own runtime is used as it is, e.g. by its descriptor classes.
    runtimeFiles = strings(0, 1);
    if runtimeNamespace ~= "protogen.runtime"
        runtimeFiles = copyRuntime(opts.OutputFolder, runtimeNamespace);
        registryFile = fullfile(namespaceFolder(opts.OutputFolder, runtimeNamespace), "typeRegistry.m");
        writelines(registry, registryFile, Encoding="UTF-8");
    end
    typeFiles = strings(nTypes, 1);
    for idxType = 1:nTypes
        folder = namespaceFolder(opts.OutputFolder, types(idxType).namespace);
        typeFiles(idxType) = fullfile(folder, types(idxType).shortName + ".m");
        writelines(sources{idxType}, typeFiles(idxType), Encoding="UTF-8");
    end
    writtenFiles = [typeFiles; runtimeFiles];
end

function idxNamed = findNamedFiles(files, protoFiles)
    %FINDNAMEDFILES  Indices of the files of a descriptor set that were named.
    %   PROTOFILES are the names that the caller gave: files on disk, or the
    %   names of protoc. A descriptor set holds every file under its name
    %   relative to the proto path, e.g. "sub/person.proto", so a file on disk
    %   is found by the end of its name; of several candidates the longest
    %   wins. Without PROTOFILES, the last file of the set is the named one.

    arguments
        files (:,1) struct
        protoFiles (1,:) string
    end

    import protogen.internal.valueOr

    if isempty(protoFiles)
        idxNamed = numel(files);
        return
    end
    setNames = strings(numel(files), 1);
    for idxFile = 1:numel(files)
        setNames(idxFile) = valueOr(files(idxFile), "name", "");
    end
    given = replace(protoFiles, "\", "/");
    idxNamed = zeros(1, numel(given));
    for idxGiven = 1:numel(given)
        % endsWith with several patterns is true if any of them fits, hence one call per name.
        isSuffix = arrayfun(@(setName) endsWith(given(idxGiven), "/" + setName), setNames);
        isCandidate = setNames ~= "" & (setNames == given(idxGiven) | isSuffix);
        if ~any(isCandidate)
            error("protogen:generate:fileNotFound", "The descriptor set holds no file %s.", protoFiles(idxGiven));
        end
        idxCandidates = find(isCandidate);
        [~, idxLongest] = max(strlength(setNames(idxCandidates)));
        idxNamed(idxGiven) = idxCandidates(idxLongest);
    end
end

function descriptorBytes = runProtoc(protoFiles, protoPath, protoc)
    %RUNPROTOC  Let protoc parse the proto files and return the descriptor set.

    arguments
        protoFiles (1,:) string
        protoPath (1,:) string
        protoc (1,1) string
    end

    import protogen.internal.findProtoc
    import protogen.internal.readBytes
    import protogen.internal.shellQuote

    if isempty(protoFiles)
        error("protogen:generate:noInput", "Name at least one proto file or a descriptor set.");
    end
    % protoc knows the files of google/protobuf by name, without a file on disk.
    isBuiltIn = startsWith(protoFiles, "google/protobuf/") & ~isfile(protoFiles);
    for protoFile = protoFiles(~isBuiltIn)
        if ~isfile(protoFile)
            error("protogen:generate:fileNotFound", "The proto file %s does not exist.", protoFile);
        end
    end
    if isempty(protoPath)
        ownFiles = protoFiles(~isBuiltIn);
        folders = strings(1, numel(ownFiles));
        for idxFile = 1:numel(ownFiles)
            folder = fileparts(ownFiles(idxFile));
            if folder == ""
                folder = ".";
            end
            folders(idxFile) = folder;
        end
        protoPath = unique(folders, "stable");
    end
    % protoc splits a list of folders like the search path of the system: at a
    % colon, on Windows at a semicolon. Text that is such a list may pass, but
    % the name of one folder must not be torn apart.
    isSplit = contains(protoPath, pathsep) & isfolder(protoPath);
    if any(isSplit)
        error("protogen:generate:invalidFolder", ...
            "The folder %s cannot be passed to protoc, which takes ""%s"" for the end of a folder name. " ...
            + "Rename the folder, or name a folder above it with the option ProtoPath.", ...
            protoPath(find(isSplit, 1)), pathsep);
    end

    protoc = findProtoc(protoc);
    descriptorFile = string(tempname) + ".binpb";
    removeFile = onCleanup(@() deleteIfPresent(descriptorFile));
    % protoc reads the arguments in the file args.proto if a name is
    % @args.proto, and takes a name with a hyphen in front for an option. Either
    % could make it write other files or start a program.
    isArgument = startsWith(protoFiles, ["@", "-"]);
    protoFiles(isArgument) = "./" + protoFiles(isArgument);
    % Every name is quoted, so that the shell neither splits nor expands it.
    command = join([shellQuote(protoc), "--include_imports", ...
        "--descriptor_set_out=" + shellQuote(descriptorFile), ...
        "--proto_path=" + shellQuote(protoPath), shellQuote(protoFiles)], " ");
    [status, output] = system(command);
    if status ~= 0
        error("protogen:protoc:failed", "protoc reported an error:\n%s", output);
    end
    output = strip(string(output));
    if output ~= ""
        warning("protogen:protoc:warning", "protoc reported:\n%s", output);
    end
    descriptorBytes = readBytes(descriptorFile);
end

function deleteIfPresent(filename)
    %DELETEIFPRESENT  Delete a file that may not exist.

    arguments
        filename (1,1) string
    end

    if isfile(filename)
        delete(filename);
    end
end

function folder = namespaceFolder(outputFolder, namespace)
    %NAMESPACEFOLDER  Create and return the folder of a MATLAB namespace.

    arguments
        outputFolder (1,1) string
        namespace (1,1) string
    end

    folder = fullfile(outputFolder, join("+" + split(namespace, "."), filesep));
    if ~isfolder(folder)
        mkdir(folder);
    end
end

function runtimeFiles = copyRuntime(outputFolder, runtimeNamespace)
    %COPYRUNTIME  Write the runtime functions into the namespace of the generated code.
    %   The functions refer to each other by namespace, which is rewritten.

    arguments
        outputFolder (1,1) string
        runtimeNamespace (1,1) string
    end

    sourceFolder = fullfile(fileparts(mfilename("fullpath")), "+runtime");
    listing = dir(fullfile(sourceFolder, "*.m"));
    targetFolder = namespaceFolder(outputFolder, runtimeNamespace);
    nFiles = numel(listing);
    runtimeFiles = strings(nFiles, 1);
    for idxFile = 1:nFiles
        lines = readlines(fullfile(sourceFolder, listing(idxFile).name), Encoding="UTF-8");
        lines = replace(lines, "protogen.runtime", runtimeNamespace);
        % readlines returns a last empty element for the final line break.
        if lines(end) == ""
            lines(end) = [];
        end
        runtimeFiles(idxFile) = fullfile(targetFolder, listing(idxFile).name);
        writelines(lines, runtimeFiles(idxFile), Encoding="UTF-8");
    end
end
