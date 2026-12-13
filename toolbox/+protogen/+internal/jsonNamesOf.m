function names = jsonNamesOf(enumValues)
    %JSONNAMESOF  Names that a schema gives to enum values for JSON.
    %
    %   names = jsonNamesOf(enumValues) returns a string column with the JSON
    %   name of every element of ENUMVALUES, a column of
    %   EnumValueDescriptorProto structs, and <missing> for a value that keeps
    %   its declared name. An empty text is a valid JSON name; an option that
    %   sets no text, (pb.enumvalue.json) = {}, counts as none.
    %
    %   Since edition 2026, a schema sets such a name with the option
    %   (pb.enumvalue.json).string of google/protobuf/json_enumvalue_options.proto.
    %   It is an extension of EnumValueOptions, so the descriptor classes
    %   keep it among the unknown fields: field 998 holds a message whose
    %   field 1 is the name.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        enumValues (:,1) struct
    end

    import protogen.internal.valueOr
    import protogen.runtime.gatherBytes
    import protogen.runtime.readText
    import protogen.runtime.splitFields

    names = repmat(string(missing), numel(enumValues), 1);
    for idxValue = 1:numel(enumValues)
        options = valueOr(enumValues(idxValue), "options", []);
        bytes = valueOr(options, "unknownFields", zeros(1, 0, "uint8"));
        [numbers, wireTypes, idxStarts, idxEnds] = splitFields(bytes);
        isOption = numbers == 998 & wireTypes == 2;
        if ~any(isOption)
            continue
        end
        % Several occurrences are parts of one message.
        bytes = gatherBytes(bytes, idxStarts(isOption), idxEnds(isOption));
        [numbers, wireTypes, idxStarts, idxEnds] = splitFields(bytes);
        idxName = find(numbers == 1 & wireTypes == 2, 1, "last");
        if ~isempty(idxName)
            names(idxValue) = readText(bytes(idxStarts(idxName):idxEnds(idxName)), true);
        end
    end
end
