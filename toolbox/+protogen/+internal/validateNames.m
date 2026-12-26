function validateNames(types, runtimeNamespace)
    %VALIDATENAMES  Reject names of a schema that the generated code cannot carry.
    %
    %   validateNames(types, runtimeNamespace) checks the names of TYPES, the
    %   list of collectTypes, and of the namespace of the runtime functions,
    %   before a file is written:
    %
    %   - Every name of the schema (package, message, enum, service, field,
    %     oneof, enum value, method) must be an identifier of the proto
    %     language. protoc guarantees that, but a descriptor set or the request
    %     of a plugin may come from anywhere, and these names end up in file
    %     names, comments and code.
    %   - Every part of a MATLAB namespace and every class name must be a name
    %     that MATLAB accepts: it starts with a letter, is no keyword and is
    %     not longer than the MATLAB that generates the code allows (63
    %     characters before R2025a) or a file name can be. This also keeps
    %     "..", slashes and the like out of the paths of the written files.
    %   - A class must not have one of the few other names that MATLAB
    %     reserves in a classdef, e.g. events. A namespace may.
    %   - A class must not be named like one of its own static methods, e.g.
    %     schema, because MATLAB would take that method for the constructor.
    %   - Two classes, or two namespaces, must not differ only in case,
    %     because the file systems of Windows and macOS would hold only one of
    %     them.
    %   - A class and a namespace may share a name: the namespace of a message
    %     holds the types that are nested in it. A type in such a namespace
    %     must not be named like a static method of the class, e.g. decode,
    %     because MATLAB would then find the type instead of the method.
    %   - The namespace of the runtime functions must not be the one of a
    %     class or lie below it.
    %   - A class in the namespace of the runtime functions must not have the
    %     name of one of them, because its file would replace the function.
    %
    %   Throws protogen:generate:invalidName or protogen:generate:nameClash.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        types (:,1) struct
        runtimeNamespace (1,1) string
    end

    import protogen.internal.valueOr

    % MATLAB rejects a classdef of these names, although iskeyword does not
    % list them. Found with R2026b by trying the names of its functions.
    reservedClassNames = ["ans", "enumeration", "events", "methods", "properties"];
    memberFields = dictionary(["message", "enum", "service"], ["field", "value", "method"]);
    for idxType = 1:numel(types)
        type = types(idxType);
        memberNames = namesOf(valueOr(type.descriptor, memberFields(type.kind), []));
        oneofNames = namesOf(valueOr(type.descriptor, "oneof_decl", []));
        requireProtoNames([split(type.protoName, "."); memberNames; oneofNames], type);
        requireMatlabNames([split(type.namespace, "."); type.shortName], ...
            "The " + type.kind + " " + type.protoName + " would become the MATLAB class " ...
            + type.className);
        if ismember(type.shortName, reservedClassNames)
            error("protogen:generate:invalidName", ...
                "The %s %s cannot be generated: MATLAB reserves the name ""%s"" and allows no class to have it.", ...
                type.kind, type.protoName, type.shortName);
        end
    end
    requireMatlabNames(split(runtimeNamespace, "."), "The namespace of the runtime functions is " + runtimeNamespace);

    % Namespaces with all their parents, because each of them is a folder.
    namespaces = unique([reshape([types.namespace], [], 1); runtimeNamespace]);
    parents = cell(numel(namespaces), 1);
    for idxNamespace = 1:numel(namespaces)
        parts = split(namespaces(idxNamespace), ".");
        parents{idxNamespace} = arrayfun(@(nParts) join(parts(1:nParts), "."), (1:numel(parts))');
    end
    namespaces = unique(vertcat(parents{:}));
    % A string column also without types, so that it can be compared with text.
    classes = reshape([types.className, strings(1, 0)], [], 1);
    requireDistinct(classes, "classes");
    requireDistinct(namespaces, "namespaces");

    % The static methods of the generated classes, see emitMessage, emitEnum
    % and emitService. A new method must be added here.
    methodNames = dictionary(["message", "enum", "service"], ...
        {["new", "decode", "encode", "toJson", "fromJson", "withDefaults", "get", "schema"], ...
        ["values", "toName", "fromName", "jsonNames"], "rpcs"});
    for idxType = 1:numel(types)
        type = types(idxType);
        own = methodNames(type.kind);
        if ismember(type.shortName, own{1})
            error("protogen:generate:nameClash", ...
                "The %s %s is named like the method %s of its own class: MATLAB would take that method for " ...
                + "the constructor of the class.", type.kind, type.protoName, type.shortName);
        end
        idxOuter = find(classes == type.namespace, 1);
        if isempty(idxOuter)
            continue
        end
        hidden = methodNames(types(idxOuter).kind);
        if ismember(type.shortName, hidden{1})
            error("protogen:generate:nameClash", ...
                "The %s %s would hide the method %s of the class %s: MATLAB finds a class in the " ...
                + "namespace of another class before a static method of that name.", ...
                type.kind, type.protoName, type.shortName, type.namespace);
        end
    end
    isBelowClass = classes == runtimeNamespace | startsWith(runtimeNamespace, classes + ".");
    if any(isBelowClass)
        error("protogen:generate:nameClash", ...
            "The namespace of the runtime functions, %s, is the one of the class %s or lies below it. " ...
            + "That namespace holds the types that are nested in the class.", ...
            runtimeNamespace, classes(find(isBelowClass, 1)));
    end
    % Case does not count, because it does not on Windows and macOS.
    listing = dir(fullfile(fileparts(fileparts(mfilename("fullpath"))), "+runtime", "*.m"));
    runtimeClasses = runtimeNamespace + "." + extractBefore(string({listing.name}), ".m");
    isRuntimeFunction = ismember(lower(classes), lower(runtimeClasses));
    if any(isRuntimeFunction)
        error("protogen:generate:nameClash", ...
            "The class %s would replace the runtime function of the same name. Choose another namespace for the " ...
            + "runtime functions with the option RuntimeNamespace.", classes(find(isRuntimeFunction, 1)));
    end
end

function requireDistinct(names, kind)
    %REQUIREDISTINCT  Throw if two names are the same or differ only in case.

    arguments
        names (:,1) string
        kind (1,1) string
    end

    [~, idxFirst] = unique(lower(names), "stable");
    if numel(idxFirst) < numel(names)
        idxClash = find(~ismember(1:numel(names), idxFirst), 1);
        other = names(find(lower(names) == lower(names(idxClash)), 1));
        error("protogen:generate:nameClash", ...
            "The MATLAB %s %s and %s are the same or differ only in case. " ...
            + "A file system that ignores case cannot hold both.", kind, other, names(idxClash));
    end
end

function names = namesOf(descriptors)
    %NAMESOF  Names of an array of descriptors as string column; [] yields none.

    arguments
        descriptors
    end

    names = strings(0, 1);
    if ~isempty(descriptors)
        names = reshape([descriptors.name], [], 1);
    end
end

function requireProtoNames(names, type)
    %REQUIREPROTONAMES  Throw if a name is no identifier of the proto language.

    arguments
        names (:,1) string
        type (1,1) struct
    end

    import protogen.internal.commentText

    isValid = matches(names, regexpPattern("[A-Za-z_][A-Za-z0-9_]*"));
    if ~all(isValid)
        error("protogen:generate:invalidName", ...
            "The schema in %s holds the name ""%s"", which is no identifier of the proto language.", ...
            commentText(type.fileName), commentText(names(find(~isValid, 1))));
    end
end

function requireMatlabNames(names, context)
    %REQUIREMATLABNAMES  Throw if a name cannot be a namespace or class of MATLAB.

    arguments
        names (:,1) string
        context (1,1) string
    end

    import protogen.internal.commentText

    % namelengthmax is 63 before R2025a and 2048 since then. The names become
    % files and folders, and file systems allow 255 characters for these: two
    % are needed for ".m".
    nMaxLength = min(namelengthmax, 253);
    isValid = matches(names, regexpPattern("[A-Za-z][A-Za-z0-9_]*")) & strlength(names) <= nMaxLength ...
        & ~arrayfun(@iskeyword, names);
    if ~all(isValid)
        error("protogen:generate:invalidName", ...
            "%s, but ""%s"" is no valid name in MATLAB: a name starts with a letter, holds letters, digits " ...
            + "and underscores, is no keyword and has at most %d characters.", ...
            commentText(context), commentText(names(find(~isValid, 1))), nMaxLength);
    end
end
