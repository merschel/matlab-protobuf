function [isSpecial, message] = jsonWellKnownValue(info, node, isIgnoringUnknown)
    %JSONWELLKNOWNVALUE  Message of a well-known type from its own JSON form.
    %
    %   [isSpecial, message] = jsonWellKnownValue(info, node, isIgnoringUnknown)
    %   converts NODE, a value of jsonParse, to a message of the type given by
    %   the schema INFO, if that type is one of the types of google.protobuf
    %   with a JSON form of their own, see jsonWellKnownText.
    %
    %   isSpecial is false for all other types; MESSAGE is [] then.
    %
    %   See also protogen.runtime.jsonWellKnownText, protogen.runtime.jsonMessageValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        info (1,1) struct
        node
        isIgnoringUnknown (1,1) logical
    end

    import protogen.runtime.isInJsonRange
    import protogen.runtime.jsonElements
    import protogen.runtime.jsonMessageValue
    import protogen.runtime.jsonScalarValue
    import protogen.runtime.jsonWellKnownNames
    import protogen.runtime.typeRegistry

    isSpecial = true;
    kind = extractAfter(info.fullName, "google.protobuf.");
    if ~ismember(info.fullName, jsonWellKnownNames())
        isSpecial = false;
        message = [];
        return
    end
    message = feval(info.className + ".new");
    isObject = isstruct(node) && isfield(node, "keys");
    % Arrays of numbers or plain strings arrive as one text, see jsonParse.
    isArray = iscell(node) || (isstruct(node) && ~isObject);
    switch kind
        case "Timestamp"
            % [0-9], because \d also matches the digits of other scripts.
            tokens = textTokens(node, kind, ...
                "^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(\.[0-9]{1,9})?" ...
                + "(Z|[+-][0-9]{2}:[0-9]{2})$");
            parts = double(tokens(1:6));
            % datetime would carry a month 13 or an hour 25 over into the next
            % year or day instead of rejecting it.
            isDate = parts(1) >= 1 && parts(2) >= 1 && parts(2) <= 12 && parts(3) >= 1;
            if ~isDate || parts(3) > eomday(parts(1), parts(2)) || parts(4) > 23 || parts(5) > 59 || parts(6) > 59
                invalid(kind);
            end
            time = datetime(parts(1), parts(2), parts(3), parts(4), parts(5), parts(6), TimeZone="UTC");
            seconds = posixtime(time);
            if tokens(8) ~= "Z"
                % The text gives local time; an offset of +01:00 is one hour ahead of UTC.
                offset = double(split(extractAfter(tokens(8), 1), ":"));
                if offset(1) > 23 || offset(2) > 59
                    invalid(kind);
                end
                offsetSeconds = offset(1) * 3600 + offset(2) * 60;
                if startsWith(tokens(8), "-")
                    offsetSeconds = -offsetSeconds;
                end
                seconds = seconds - offsetSeconds;
            end
            if ~isInJsonRange(seconds, kind)
                invalid(kind);
            end
            message.seconds = int64(seconds);
            message.nanos = int32(nanosOf(tokens(7)));
        case "Duration"
            tokens = textTokens(node, kind, "^(-?)([0-9]+)(\.[0-9]{1,9})?s$");
            seconds = jsonScalarValue(tokens(2), "int64", "");
            if ~isInJsonRange(seconds, kind)
                invalid(kind);
            end
            nanos = nanosOf(tokens(3));
            if tokens(1) == "-"
                seconds = -seconds;
                nanos = -nanos;
            end
            message.seconds = seconds;
            message.nanos = int32(nanos);
        case "Struct"
            if ~isObject
                invalid(kind);
            end
            valueClass = info.fields(1).className;
            for idxMember = 1:numel(node.keys)
                message.fields(node.keys(idxMember)) = ...
                    jsonMessageValue(valueClass, node.values{idxMember}, isIgnoringUnknown);
            end
        case "Value"
            fieldNames = [info.fields.name];
            if isObject
                message.struct_value = jsonMessageValue(info.fields(fieldNames == "struct_value").className, ...
                    node, isIgnoringUnknown);
            elseif isArray
                message.list_value = jsonMessageValue(info.fields(fieldNames == "list_value").className, ...
                    node, isIgnoringUnknown);
            elseif isstring(node)
                message.string_value = node;
            elseif islogical(node)
                message.bool_value = node;
            elseif ischar(node)
                message.number_value = jsonScalarValue(node, "double", "");
            else
                message.null_value = int32(0);
            end
        case "ListValue"
            if ~isArray
                invalid(kind);
            end
            node = jsonElements(node);
            valueClass = info.fields(1).className;
            elements = cell(numel(node), 1);
            for idxElement = 1:numel(node)
                elements{idxElement} = jsonMessageValue(valueClass, node{idxElement}, isIgnoringUnknown);
            end
            if ~isempty(elements)
                message.values = vertcat(elements{:});
            end
        case "FieldMask"
            if ~isstring(node)
                invalid(kind);
            end
            if contains(node, "_")
                % The JSON form holds no underscore; with one, the path
                % would not be written back as it was read.
                invalid(kind);
            end
            if strlength(node) > 0
                % Paths are read from lowerCamelCase: user.displayName -> user.display_name.
                message.paths = regexprep(split(node, ","), "([A-Z])", "_${lower($1)}");
            end
        case "Any"
            if ~isObject
                invalid(kind);
            end
            isType = node.keys == "@type";
            if ~any(isType)
                if isempty(node.keys)
                    return
                end
                error("protobuf:json:invalidValue", "The JSON object of an Any has no member ""@type"".");
            end
            if nnz(isType) > 1
                error("protobuf:json:invalidValue", "The JSON object of an Any has the member ""@type"" twice.");
            end
            typeUrl = node.values{isType};
            if ~isstring(typeUrl)
                invalid(kind);
            end
            typeName = regexprep(typeUrl, "^.*/", "");
            registry = typeRegistry();
            if ~isKey(registry, typeName)
                error("protobuf:json:unknownType", ...
                    "The type %s of an Any is not among the generated messages.", typeName);
            end
            packedClass = registry(typeName);
            if ismember(typeName, jsonWellKnownNames())
                isValue = node.keys == "value";
                if nnz(isValue) ~= 1
                    error("protobuf:json:invalidValue", ...
                        "The JSON object of an Any with the type %s needs one member ""value"".", typeName);
                end
                isOther = ~(isType | isValue);
                if any(isOther) && ~isIgnoringUnknown
                    error("protobuf:json:unknownField", ...
                        "The JSON object of an Any with the type %s has the unknown member ""%s"".", ...
                        typeName, node.keys(find(isOther, 1)));
                end
                packed = jsonMessageValue(packedClass, node.values{isValue}, isIgnoringUnknown);
            else
                rest = struct("keys", node.keys(~isType), "values", {node.values(~isType)});
                packed = jsonMessageValue(packedClass, rest, isIgnoringUnknown);
            end
            message.type_url = typeUrl;
            message.value = feval(packedClass + ".encode", packed);
        otherwise
            % The wrappers: the JSON value is the wrapped value itself.
            message.value = jsonScalarValue(node, info.fields(1).type, "");
    end
end

function tokens = textTokens(node, kind, pattern)
    %TEXTTOKENS  Parts of the JSON string of a Timestamp or Duration.

    arguments
        node
        kind (1,1) string
        pattern (1,1) string
    end

    if ~isstring(node)
        invalid(kind);
    end
    tokens = regexp(node, pattern, "tokens", "once");
    if isempty(tokens)
        invalid(kind);
    end
end

function nanos = nanosOf(fractionText)
    %NANOSOF  Nanoseconds of fractional seconds such as ".25"; 0 for "".

    arguments
        fractionText (1,1) string
    end

    nanos = 0;
    if strlength(fractionText) > 1
        digits = pad(extractAfter(fractionText, 1), 9, "right", "0");
        nanos = double(digits);
    end
end

function invalid(kind)
    %INVALID  Throw the error for a JSON value that does not fit a well-known type.

    arguments
        kind (1,1) string
    end

    throwAsCaller(MException("protobuf:json:invalidValue", ...
        "The JSON value is not valid for google.protobuf.%s.", kind));
end
