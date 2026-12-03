function features = fileFeatures(file)
    %FILEFEATURES  Features that a proto file starts with.
    %
    %   features = fileFeatures(file) returns the features of the syntax or
    %   edition of the FileDescriptorProto FILE, with the overrides of its
    %   file options applied. The result is a struct of int32 enum numbers of
    %   google.protobuf.FeatureSet:
    %
    %     field_presence           1 EXPLICIT, 2 IMPLICIT, 3 LEGACY_REQUIRED
    %     enum_type                1 OPEN, 2 CLOSED
    %     repeated_field_encoding  1 PACKED, 2 EXPANDED
    %     utf8_validation          2 VERIFY, 3 NONE
    %     message_encoding         1 LENGTH_PREFIXED, 2 DELIMITED
    %     json_format              1 ALLOW, 2 LEGACY_BEST_EFFORT
    %
    %   All six are resolved, so that the struct mirrors the FeatureSet of the
    %   specification. The generator reads five of them: json_format only says
    %   how strictly protoc checks the JSON names of a file and does not
    %   change the generated code.
    %
    %   proto2 and proto3 are treated as editions with fixed features, as the
    %   protobuf documentation defines them (https://protobuf.dev/editions/
    %   features/). The editions 2023, 2024 and 2026 have the same defaults for
    %   these features. The features that the editions 2024 and 2026 added
    %   (enforce_naming_style, default_symbol_visibility, enforce_proto_limits)
    %   are rules that protoc checks itself; they do not change the generated
    %   code and are ignored here.
    %
    %   Throws protogen:generate:unsupported for other editions, because their
    %   defaults are not known.
    %
    %   See also protogen.internal.resolveFeatures.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        file (1,1) struct
    end

    import protogen.internal.resolveFeatures
    import protogen.internal.supportedEditions
    import protogen.internal.valueOr

    syntax = valueOr(file, "syntax", "proto2");
    edition = double(valueOr(file, "edition", int32(0)));
    if syntax == "editions" && edition == 0
        edition = editionOfUnknownFields(file);
    end
    if syntax == "proto3"
        defaults = [2 1 1 2 1 1];
    elseif syntax == "proto2"
        defaults = [1 2 2 3 1 2];
    elseif syntax == "editions" && ismember(edition, supportedEditions())
        defaults = [1 1 1 2 1 1];
    else
        error("protogen:generate:unsupported", ...
            "%s uses the syntax %s with edition number %d, which is not supported.", ...
            valueOr(file, "name", "The file"), syntax, edition);
    end
    names = ["field_presence", "enum_type", "repeated_field_encoding", "utf8_validation", ...
        "message_encoding", "json_format"];
    features = struct();
    for idxName = 1:numel(names)
        features.(names(idxName)) = int32(defaults(idxName));
    end
    features = resolveFeatures(features, valueOr(file, "options", []));
end

function edition = editionOfUnknownFields(file)
    %EDITIONOFUNKNOWNFIELDS  Edition number that the descriptor classes did not know.
    %   Edition is a closed enum. An edition that is newer than the
    %   descriptor.proto from which the classes in protogen.descriptor were
    %   generated is therefore not stored in the field edition, but kept among
    %   the unknown fields as field 14 of the FileDescriptorProto. Returns 0 if
    %   it is not there either.

    arguments
        file (1,1) struct
    end

    import protogen.internal.valueOr
    import protogen.runtime.readScalar
    import protogen.runtime.splitFields

    edition = 0;
    unknown = valueOr(file, "unknownFields", zeros(1, 0, "uint8"));
    [numbers, wireTypes, idxStarts, idxEnds] = splitFields(unknown);
    idxField = find(numbers == 14 & wireTypes == 0, 1, "last");
    if ~isempty(idxField)
        edition = double(readScalar(int32(0), unknown, idxStarts(idxField), idxEnds(idxField), 0, "int32"));
    end
end
