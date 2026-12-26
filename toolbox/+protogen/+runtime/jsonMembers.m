function members = jsonMembers(info, message, isPretty, level)
    %JSONMEMBERS  Members of the JSON object of a message.
    %
    %   members = jsonMembers(info, message, isPretty, level) returns a string
    %   column with one "name": value text per field of MESSAGE that is
    %   written. INFO is the schema of the message class, LEVEL the nesting
    %   level of the message.
    %
    %   Fields without presence are omitted at their default value, fields with
    %   presence when they are not set, repeated and map fields when they are
    %   empty. The names are the JSON names of the schema.
    %
    %   See also protogen.runtime.jsonMessageText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        info (1,1) struct
        message (1,1) struct
        isPretty (1,1) logical
        level (1,1) double
    end

    import protogen.runtime.checkSingular
    import protogen.runtime.jsonJoin
    import protogen.runtime.jsonMessageText
    import protogen.runtime.jsonScalarText

    separator = ":";
    elementSeparator = ",";
    if isPretty
        separator = ": ";
        elementSeparator = ", ";
    end

    fields = info.fields;
    nFields = numel(fields);
    members = strings(nFields, 1);
    isWritten = false(nFields, 1);
    for idxField = 1:nFields
        field = fields(idxField);
        value = message.(field.name);
        if field.isMap
            if ~isConfigured(value) || numEntries(value) == 0
                continue
            end
            mapKeys = keys(value);
            mapValues = values(value);
            nEntries = numel(mapKeys);
            if field.valueType == "message"
                valueTexts = strings(nEntries, 1);
                for idxEntry = 1:nEntries
                    valueTexts(idxEntry) = jsonMessageText(field.className, mapValues(idxEntry), isPretty, level + 2);
                end
            else
                valueTexts = jsonScalarText(mapValues, field.valueType, field.className, field.typeName);
            end
            keyTexts = mapKeyTexts(mapKeys, field.keyType);
            valueText = jsonJoin("{", keyTexts + separator + valueTexts, "}", isPretty, level + 2);
        elseif field.isRepeated
            if isempty(value)
                continue
            end
            if field.type == "message"
                elementTexts = strings(numel(value), 1);
                for idxElement = 1:numel(value)
                    elementTexts(idxElement) = jsonMessageText(field.className, value(idxElement), isPretty, level + 2);
                end
                valueText = jsonJoin("[", elementTexts, "]", isPretty, level + 2);
            else
                % Scalars stay on one line, also in the pretty form.
                valueText = "[" + join(jsonScalarText(value, field.type, field.className, field.typeName), elementSeparator) + "]";
            end
        else
            isEmptyBytes = field.type == "bytes" && isa(value, "uint8");
            if isempty(value) && ~isEmptyBytes
                % Not set, or a field without presence that was cleared with [].
                % An empty uint8 array is the empty value of a bytes field.
                continue
            end
            if field.type ~= "message"
                checkSingular(value, field.type);
            end
            if ~field.hasPresence && isDefault(value, field.type)
                continue
            end
            if field.type == "message"
                valueText = jsonMessageText(field.className, value, isPretty, level + 1);
            else
                valueText = jsonScalarText(value, field.type, field.className, field.typeName);
            end
        end
        members(idxField) = jsonencode(field.jsonName) + separator + valueText;
        isWritten(idxField) = true;
    end
    members = members(isWritten);
end

function texts = mapKeyTexts(mapKeys, keyType)
    %MAPKEYTEXTS  JSON text of the keys of a map, which are always strings.
    %   Numbers are converted to the class of KEYTYPE, as encode does, so that
    %   2.7 is written as "3". Keys that are text are written as they are.

    arguments
        mapKeys (:,1)
        keyType (1,1) string
    end

    import protogen.runtime.jsonScalarText

    if isstring(mapKeys) || keyType == "string"
        texts = jsonScalarText(string(mapKeys), "string", "");
    else
        % 64-bit integers are in quotes already, the other types are not.
        texts = """" + erase(jsonScalarText(mapKeys, keyType, ""), """") + """";
    end
end

function isAtDefault = isDefault(value, type)
    %ISDEFAULT  True if a scalar holds the default value of its type.

    arguments
        value
        type (1,1) string
    end

    switch type
        case "string"
            isAtDefault = strlength(value) == 0;
        case "bytes"
            isAtDefault = isempty(value);
        case {"double", "float"}
            % Negative zero equals 0, but it is not the default value.
            isAtDefault = value == 0 && 1 / value > 0;
        otherwise
            isAtDefault = value == 0;
    end
end
