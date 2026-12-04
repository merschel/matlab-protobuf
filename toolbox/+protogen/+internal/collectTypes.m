function types = collectTypes(files, namespaceOption, mainPackage)
    %COLLECTTYPES  List all messages, enums and services with their MATLAB names.
    %
    %   types = collectTypes(files, namespaceOption, mainPackage) flattens the
    %   nested messages and enums of FILES, a column of FileDescriptorProto
    %   structs, and adds their services. The result is a column struct array:
    %
    %     fullName    full proto name with leading dot, e.g. ".pkg.Outer.Inner",
    %                 as fields refer to their type
    %     protoName   full proto name without the dot, e.g. "pkg.Outer.Inner"
    %     kind        "message", "enum" or "service"
    %     namespace   MATLAB namespace of the class, e.g. "pkg", and
    %                 "pkg.Outer" for a type that is nested in Outer
    %     shortName   class name without namespace, e.g. "Inner"; the name of
    %                 the file of the class
    %     className   MATLAB class with its namespace, e.g. "pkg.Outer.Inner"
    %     descriptor  DescriptorProto, EnumDescriptorProto or ServiceDescriptorProto
    %     fileName    proto file that defines the type
    %     features    resolved features of the type, see fileFeatures
    %     isMapEntry  true for the entry message of a map field
    %
    %   MATLAB has no nested classes, but a namespace may be named like a
    %   class. A type that is nested in the message Outer therefore becomes a
    %   class in the namespace pkg.Outer, next to the class pkg.Outer itself,
    %   and is called by its name of the schema, pkg.Outer.Inner.
    %
    %   The MATLAB namespace is the proto package. NAMESPACEOPTION, if not "",
    %   replaces the package MAINPACKAGE in every file that has it; files with
    %   another package keep theirs.
    %
    %   Throws protogen:generate:missingNamespace for a file without package
    %   and without replacement, and protogen:generate:nameClash if two types
    %   map to the same class.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        files (:,1) struct
        namespaceOption (1,1) string
        mainPackage (1,1) string
    end

    import protogen.internal.fileFeatures
    import protogen.internal.valueOr

    parts = cell(numel(files), 1);
    for idxFile = 1:numel(files)
        file = files(idxFile);
        package = valueOr(file, "package", "");
        fileName = valueOr(file, "name", "");
        namespace = package;
        if namespaceOption ~= "" && package == mainPackage
            namespace = namespaceOption;
        end
        if namespace == ""
            error("protogen:generate:missingNamespace", ...
                "%s has no package. Name the MATLAB namespace with the option Namespace.", fileName);
        end
        protoPrefix = ".";
        if package ~= ""
            protoPrefix = "." + package + ".";
        end
        template = struct("fullName", "", "protoName", "", "kind", "", "namespace", namespace, "shortName", "", ...
            "className", "", "descriptor", [], "fileName", fileName, "features", fileFeatures(file), ...
            "isMapEntry", false);

        services = valueOr(file, "service", struct.empty(0, 1));
        serviceTypes = repmat(template, numel(services), 1);
        for idxService = 1:numel(services)
            serviceTypes(idxService) = fillType(template, "service", services(idxService), protoPrefix);
        end
        parts{idxFile} = [
            collectLevel(valueOr(file, "message_type", struct.empty(0, 1)), ...
            valueOr(file, "enum_type", struct.empty(0, 1)), protoPrefix, template)
            serviceTypes
            ];
    end
    types = vertcat(parts{:});

    [~, idxUnique] = unique([types.className], "stable");
    if numel(idxUnique) < numel(types)
        idxClash = find(~ismember(1:numel(types), idxUnique), 1);
        error("protogen:generate:nameClash", ...
            "%s and another type both map to the MATLAB class %s.", ...
            types(idxClash).fullName, types(idxClash).className);
    end
end

function types = collectLevel(messages, enums, protoPrefix, template)
    %COLLECTLEVEL  Types of one nesting level and, recursively, of the levels below.
    %   TEMPLATE carries the namespace of the level and the features of the
    %   enclosing file or message.

    arguments
        messages (:,1) struct
        enums (:,1) struct
        protoPrefix (1,1) string
        template (1,1) struct
    end

    import protogen.internal.resolveFeatures
    import protogen.internal.valueOr

    nMessages = numel(messages);
    nEnums = numel(enums);
    parts = cell(nMessages + 1, 1);
    own = repmat(template, nMessages + nEnums, 1);
    for idxMessage = 1:nMessages
        message = messages(idxMessage);
        type = fillType(template, "message", message, protoPrefix);
        options = valueOr(message, "options", []);
        type.features = resolveFeatures(template.features, options);
        type.isMapEntry = valueOr(options, "map_entry", false);
        own(idxMessage) = type;

        % The types that the message holds get the namespace of its name.
        nestedTemplate = template;
        nestedTemplate.features = type.features;
        nestedTemplate.namespace = type.className;
        parts{idxMessage + 1} = collectLevel(valueOr(message, "nested_type", struct.empty(0, 1)), ...
            valueOr(message, "enum_type", struct.empty(0, 1)), protoPrefix + message.name + ".", nestedTemplate);
    end
    for idxEnum = 1:nEnums
        type = fillType(template, "enum", enums(idxEnum), protoPrefix);
        type.features = resolveFeatures(template.features, valueOr(enums(idxEnum), "options", []));
        own(nMessages + idxEnum) = type;
    end
    parts{1} = own;
    types = vertcat(parts{:});
end

function type = fillType(type, kind, descriptor, protoPrefix)
    %FILLTYPE  Fill the template for one message, enum or service.

    arguments
        type (1,1) struct
        kind (1,1) string
        descriptor (1,1) struct
        protoPrefix (1,1) string
    end

    type.fullName = protoPrefix + descriptor.name;
    type.protoName = extractAfter(type.fullName, 1);
    type.kind = kind;
    type.shortName = descriptor.name;
    type.className = type.namespace + "." + type.shortName;
    type.descriptor = descriptor;
end
