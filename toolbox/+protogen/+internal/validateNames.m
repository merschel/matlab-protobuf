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
    %     that MATLAB accepts: it starts with a letter, is no keyword and has
    %     at most 63 characters, the limit of R2022b, the oldest release that
    %     the generated code supports. This also keeps "..", slashes and the
    %     like out of the paths of the written files.
    %   - Two classes or namespaces must not differ only in case, because the
    %     file systems of Windows and macOS would hold only one of them, and a
    %     class must not be named like a namespace.
    %
    %   Throws protogen:generate:invalidName or protogen:generate:nameClash.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        types (:,1) struct
        runtimeNamespace (1,1) string
    end

    import protogen.internal.valueOr

    memberFields = dictionary(["message", "enum", "service"], ["field", "value", "method"]);
    for idxType = 1:numel(types)
        type = types(idxType);
        memberNames = namesOf(valueOr(type.descriptor, memberFields(type.kind), []));
        oneofNames = namesOf(valueOr(type.descriptor, "oneof_decl", []));
        requireProtoNames([split(extractAfter(type.fullName, 1), "."); memberNames; oneofNames], type);
        requireMatlabNames([split(type.namespace, "."); type.className], ...
            "The " + type.kind + " " + extractAfter(type.fullName, 1) + " would become the MATLAB class " ...
            + type.qualified);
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
    classes = reshape([types.qualified], [], 1);
    names = [classes; namespaces];
    [~, idxFirst] = unique(lower(names), "stable");
    if numel(idxFirst) < numel(names)
        idxClash = find(~ismember(1:numel(names), idxFirst), 1);
        other = names(find(lower(names) == lower(names(idxClash)), 1));
        error("protogen:generate:nameClash", ...
            "The MATLAB names %s and %s are the same or differ only in case. " ...
            + "A class and a namespace, or two of them on a file system that ignores case, cannot share a name.", ...
            other, names(idxClash));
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

    % namelengthmax of R2022b; newer releases allow more, but the generated
    % code must also run there.
    nMaxLength = 63;
    isValid = matches(names, regexpPattern("[A-Za-z][A-Za-z0-9_]*")) & strlength(names) <= nMaxLength ...
        & ~arrayfun(@iskeyword, names);
    if ~all(isValid)
        error("protogen:generate:invalidName", ...
            "%s, but ""%s"" is no valid name in MATLAB: a name starts with a letter, holds letters, digits " ...
            + "and underscores, is no keyword and has at most %d characters.", ...
            commentText(context), commentText(names(find(~isValid, 1))), nMaxLength);
    end
end
