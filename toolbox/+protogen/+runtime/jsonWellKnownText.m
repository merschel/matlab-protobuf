function [isSpecial, text] = jsonWellKnownText(info, message, isPretty, level)
    %JSONWELLKNOWNTEXT  JSON text of a well-known type with a form of its own.
    %
    %   [isSpecial, text] = jsonWellKnownText(info, message, isPretty, level)
    %   returns the JSON text of MESSAGE if its type, given by the schema INFO,
    %   is one of the types of google.protobuf that the JSON mapping writes
    %   differently from ordinary messages:
    %
    %     Timestamp            "1972-01-01T10:00:20.021Z" (RFC 3339, UTC)
    %     Duration             "1.000340012s"
    %     DoubleValue etc.     the wrapped value itself
    %     Struct               object
    %     Value                any JSON value
    %     ListValue            array
    %     FieldMask            "user.displayName,photo"
    %     Any                  object with "@type" and the fields of the packed
    %                          message, or with "@type" and "value" if the
    %                          packed message has a form of its own
    %
    %   isSpecial is false for all other types; TEXT is "" then.
    %
    %   The values are taken as encode takes them: a number is converted to the
    %   class of its field, which rounds it, a field that was cleared with []
    %   has its default value, and an array in a singular field or NaN in an
    %   integer or bytes field throws protobuf:message:invalidValue.
    %
    %   See also protogen.runtime.jsonWellKnownValue, protogen.runtime.jsonMessageText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        info (1,1) struct
        message (1,1) struct
        isPretty (1,1) logical
        level (1,1) double
    end

    import protogen.runtime.isInJsonRange
    import protogen.runtime.jsonJoin
    import protogen.runtime.jsonMembers
    import protogen.runtime.jsonMessageText
    import protogen.runtime.jsonScalarText
    import protogen.runtime.jsonWellKnownNames
    import protogen.runtime.rejectMissing
    import protogen.runtime.rejectNaN
    import protogen.runtime.typeRegistry

    isSpecial = true;
    separator = ":";
    if isPretty
        separator = ": ";
    end
    kind = extractAfter(info.fullName, "google.protobuf.");
    switch kind
        case "Timestamp"
            seconds = wholeNumber(message.seconds, "int64");
            nanos = wholeNumber(message.nanos, "int32");
            if ~isInJsonRange(seconds, kind) || nanos < 0 || nanos > 999999999
                error("protobuf:json:invalidValue", ...
                    "The Timestamp is outside of the years 0001 to 9999, or its nanos are not within 0 and 999999999.");
            end
            time = datetime(seconds, ConvertFrom="posixtime", TimeZone="UTC", Format="yyyy-MM-dd'T'HH:mm:ss");
            text = """" + string(time) + fraction(nanos) + "Z""";
        case "Duration"
            seconds = wholeNumber(message.seconds, "int64");
            nanos = wholeNumber(message.nanos, "int32");
            if ~isInJsonRange(seconds, kind) || abs(nanos) > 999999999 || seconds * nanos < 0
                error("protobuf:json:invalidValue", "The Duration is out of range or has mixed signs.");
            end
            signText = "";
            if seconds < 0 || nanos < 0
                signText = "-";
            end
            text = """" + signText + compose("%d", abs(seconds)) + fraction(abs(nanos)) + "s""";
        case {"DoubleValue", "FloatValue", "Int64Value", "UInt64Value", "Int32Value", "UInt32Value", ...
                "BoolValue", "StringValue", "BytesValue"}
            type = info.fields(1).type;
            text = jsonScalarText(singularValue(message.value, type), type, "");
        case "Struct"
            map = message.fields;
            if ~isConfigured(map) || numEntries(map) == 0
                text = "{}";
            else
                mapKeys = keys(map);
                rejectMissing(mapKeys);
                mapValues = values(map);
                members = strings(numel(mapKeys), 1);
                for idxMember = 1:numel(mapKeys)
                    members(idxMember) = jsonencode(mapKeys(idxMember)) + separator ...
                        + jsonMessageText(info.fields(1).className, mapValues(idxMember), isPretty, level + 1);
                end
                text = jsonJoin("{", members, "}", isPretty, level + 1);
            end
        case "Value"
            text = valueText(info, message, isPretty, level);
        case "ListValue"
            elements = strings(numel(message.values), 1);
            for idxElement = 1:numel(message.values)
                elements(idxElement) = jsonMessageText(info.fields(1).className, message.values(idxElement), ...
                    isPretty, level + 1);
            end
            text = jsonJoin("[", elements, "]", isPretty, level + 1);
        case "FieldMask"
            % Paths are written in lowerCamelCase: user.display_name -> user.displayName.
            snakePaths = string(message.paths(:));
            rejectMissing(snakePaths);
            paths = regexprep(snakePaths, "_([a-z])", "${upper($1)}");
            % A path must read back as it was, which upper-case letters and
            % underscores that are not followed by a letter do not.
            isLossless = regexprep(paths, "([A-Z])", "_${lower($1)}") == snakePaths & ~contains(paths, "_");
            if ~all(isLossless)
                error("protobuf:json:invalidValue", ...
                    "The path %s of a FieldMask has no JSON form that reads back unchanged.", ...
                    snakePaths(find(~isLossless, 1)));
            end
            text = jsonencode(join(paths, ","));
            if isempty(paths)
                text = """""";
            end
        case "Any"
            % decode limits the nesting within the bytes of one message, but
            % the bytes of an Any are decoded only here, so a chain of them
            % would exhaust the stack of MATLAB. jsonParse reads at most 200
            % levels of brackets, so this rejects nothing that fromJson reads.
            if level >= 200
                error("protobuf:json:invalidValue", ...
                    "An Any is nested deeper than 200 levels, which fromJson would not read.");
            end
            typeUrl = string(singularValue(message.type_url, "string"));
            typeName = regexprep(typeUrl, "^.*/", "");
            % Before decode, which would convert NaN to 0.
            rejectNaN(message.value, "bytes");
            registry = typeRegistry();
            if typeName == ""
                % Without a type, the packed message cannot be written; only
                % an Any that holds nothing has a JSON form.
                if ~isempty(message.value)
                    error("protobuf:json:invalidValue", "An Any with a value needs a type_url.");
                end
                text = "{}";
                return
            end
            if ~isKey(registry, typeName)
                error("protobuf:json:unknownType", ...
                    "The type %s of an Any is not among the generated messages.", typeName);
            end
            packedClass = registry(typeName);
            packed = feval(packedClass + ".decode", message.value);
            typeMember = """@type""" + separator + jsonencode(typeUrl);
            if ismember(typeName, jsonWellKnownNames())
                members = [typeMember; """value""" + separator + jsonMessageText(packedClass, packed, isPretty, level + 1)];
            else
                members = [typeMember; jsonMembers(feval(packedClass + ".schema"), packed, isPretty, level)];
            end
            text = jsonJoin("{", members, "}", isPretty, level + 1);
        otherwise
            isSpecial = false;
            text = "";
    end
end

function text = valueText(info, message, isPretty, level)
    %VALUETEXT  JSON text of a google.protobuf.Value.

    arguments
        info (1,1) struct
        message (1,1) struct
        isPretty (1,1) logical
        level (1,1) double
    end

    import protogen.runtime.checkSingular
    import protogen.runtime.jsonMessageText
    import protogen.runtime.jsonScalarText
    import protogen.runtime.rejectNaN

    fieldNames = [info.fields.name];
    if ~isempty(message.number_value)
        checkSingular(message.number_value, "double");
        if ~isfinite(message.number_value)
            error("protobuf:json:invalidValue", "A Value cannot hold NaN or an infinite number in JSON.");
        end
        text = jsonScalarText(message.number_value, "double", "");
    elseif ~isempty(message.string_value)
        checkSingular(message.string_value, "string");
        text = jsonScalarText(message.string_value, "string", "");
    elseif ~isempty(message.bool_value)
        checkSingular(message.bool_value, "bool");
        text = jsonScalarText(message.bool_value, "bool", "");
    elseif ~isempty(message.struct_value)
        text = jsonMessageText(info.fields(fieldNames == "struct_value").className, message.struct_value, ...
            isPretty, level);
    elseif ~isempty(message.list_value)
        text = jsonMessageText(info.fields(fieldNames == "list_value").className, message.list_value, ...
            isPretty, level);
    else
        % null_value, or a Value without any kind.
        if ~isempty(message.null_value)
            checkSingular(message.null_value, "enum");
            rejectNaN(message.null_value, "enum");
        end
        text = "null";
    end
end

function value = singularValue(value, type)
    %SINGULARVALUE  Value of a singular field without presence, as encode takes it.
    %   A field that was cleared with [] has the default value of TYPE. An
    %   array throws protobuf:message:invalidValue.

    arguments
        value
        type (1,1) string
    end

    import protogen.runtime.checkSingular

    if ~isempty(value)
        checkSingular(value, type);
    elseif type == "string"
        value = "";
    elseif type ~= "bytes"
        value = 0;
    end
end

function number = wholeNumber(value, type)
    %WHOLENUMBER  Value of an integer field as double, rounded as encode does.
    %   TYPE is "int32" or "int64". NaN throws protobuf:message:invalidValue.
    %   double holds all seconds and nanos in the range exactly.

    arguments
        value
        type (1,1) string
    end

    import protogen.runtime.rejectNaN

    number = double(singularValue(value, type));
    rejectNaN(number, type);
    number = double(cast(number, type));
end

function text = fraction(nanos)
    %FRACTION  Fractional seconds with 0, 3, 6 or 9 digits, as few as possible.

    arguments
        nanos (1,1) double
    end

    if nanos == 0
        text = "";
    elseif mod(nanos, 1e6) == 0
        text = compose(".%03d", nanos / 1e6);
    elseif mod(nanos, 1e3) == 0
        text = compose(".%06d", nanos / 1e3);
    else
        text = compose(".%09d", nanos);
    end
end
