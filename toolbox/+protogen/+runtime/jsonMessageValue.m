function message = jsonMessageValue(className, node, isIgnoringUnknown)
    %JSONMESSAGEVALUE  Message of a parsed JSON value.
    %
    %   message = jsonMessageValue(className, node, isIgnoringUnknown) converts
    %   NODE, a value of jsonParse, to a struct of the generated message class
    %   CLASSNAME.
    %
    %   Names may be the JSON names or the names of the proto file; a field
    %   that is named twice throws protobuf:json:invalidValue. null leaves a
    %   field at its default. A name that the message does not have
    %   throws protobuf:json:unknownField unless ISIGNORINGUNKNOWN is set; a
    %   value that does not fit its field throws protobuf:json:invalidValue.
    %   So does a number that a closed enum does not name, because JSON has
    %   no unknown fields to keep it in; with ISIGNORINGUNKNOWN it is left
    %   out like an unknown enum name.
    %
    %   The well-known types of google.protobuf that have a JSON form of their
    %   own, e.g. Timestamp, are read from that form.
    %
    %   See also protogen.runtime.jsonParse, protogen.runtime.jsonWellKnownValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        node
        isIgnoringUnknown (1,1) logical
    end

    import protogen.runtime.jsonWellKnownValue

    info = feval(className + ".schema");
    if startsWith(info.fullName, "google.protobuf.")
        [isSpecial, message] = jsonWellKnownValue(info, node, isIgnoringUnknown);
        if isSpecial
            return
        end
    end
    if ~(isstruct(node) && isfield(node, "keys"))
        error("protobuf:json:invalidValue", "A JSON object is expected for the message %s.", info.fullName);
    end

    message = feval(className + ".new");
    fields = info.fields;
    % A key is the JSON name of a field or its name in the proto file. The
    % name of the MATLAB struct may differ from both, e.g. end_ for end.
    protoNames = strings(1, 0);
    jsonNames = strings(1, 0);
    if ~isempty(fields)
        protoNames = [fields.protoName];
        jsonNames = [fields.jsonName];
    end
    nMembers = numel(node.keys);
    seenOneofs = strings(nMembers, 1);
    isSeen = false(numel(fields), 1);
    for idxMember = 1:nMembers
        key = node.keys(idxMember);
        idxField = find(jsonNames == key | protoNames == key, 1);
        if isempty(idxField)
            if isIgnoringUnknown
                continue
            end
            error("protobuf:json:unknownField", "The message %s has no field ""%s"".", info.fullName, key);
        end
        field = fields(idxField);
        % A field named twice, also by its JSON name and its proto name,
        % would let readers disagree on which value counts.
        if isSeen(idxField)
            error("protobuf:json:invalidValue", "The field %s of %s is named more than once.", ...
                field.protoName, info.fullName);
        end
        isSeen(idxField) = true;
        value = node.values{idxMember};
        % null means "not set", except for the types that can hold a null.
        canHoldNull = field.typeName == "google.protobuf.Value" || field.typeName == "google.protobuf.NullValue";
        if isempty(value) && isa(value, "double") && ~canHoldNull
            continue
        end
        if field.oneof ~= ""
            if ismember(field.oneof, seenOneofs)
                error("protobuf:json:invalidValue", "Several members of the oneof %s of %s are set.", ...
                    field.oneof, info.fullName);
            end
            seenOneofs(idxMember) = field.oneof;
        end
        message.(field.name) = valueFromJson(field, value, message.(field.name), isIgnoringUnknown);
    end
end

function value = valueFromJson(field, node, current, isIgnoringUnknown)
    %VALUEFROMJSON  Value of a field from its parsed JSON value.
    %   CURRENT is the value that the field has so far.

    arguments
        field (1,1) struct
        node
        current
        isIgnoringUnknown (1,1) logical
    end

    import protogen.runtime.jsonElements
    import protogen.runtime.jsonNumbers
    import protogen.runtime.mapFromEntries

    if field.isMap
        if ~(isstruct(node) && isfield(node, "keys"))
            error("protobuf:json:invalidValue", "A JSON object is expected for the map field %s.", field.name);
        end
        nEntries = numel(node.keys);
        entries = struct("key", cell(nEntries, 1), "value", cell(nEntries, 1));
        isSkipped = false(nEntries, 1);
        for idxEntry = 1:nEntries
            entries(idxEntry).key = keyValue(node.keys(idxEntry), field.keyType);
            [entries(idxEntry).value, isSkipped(idxEntry)] = singleValue(field.valueType, field.className, ...
                node.values{idxEntry}, [], isIgnoringUnknown, closedEnumName(field));
        end
        entries = entries(~isSkipped);
        defaultValue = [];
        if field.valueType == "message"
            defaultValue = feval(field.className + ".new");
        end
        value = mapFromEntries(current, entries, defaultValue);
    elseif field.isRepeated
        % Arrays of numbers and of plain strings arrive as one text and are
        % converted in one call where the field type allows it.
        isIntegerType = contains(field.type, "int") || contains(field.type, "fixed");
        if isstruct(node) && isfield(node, "numbers") ...
                && ~ismember(field.type, ["message", "string", "bytes", "bool"])
            value = jsonNumbers(node.numbers, field.type);
            if closedEnumName(field) ~= ""
                isNamed = namedInClosedEnum(value, field.className, closedEnumName(field), isIgnoringUnknown);
                value = value(isNamed);
                if isempty(value)
                    value = current;
                end
            end
            return
        elseif isstruct(node) && isfield(node, "texts") && isIntegerType ...
                && ~isempty(regexp(node.texts, '^\s*"-?[0-9]+"(\s*,\s*"-?[0-9]+")*\s*$', "once"))
            % Integers may be written as strings; 64-bit integers always are.
            % Only strings of the digits 0 to 9 take the fast way, because without
            % their quotes "2x" or " 7" could pass as numbers. Any other text
            % is checked element by element below.
            value = jsonNumbers(erase(node.texts, '"'), field.type);
            return
        elseif isstruct(node) && isfield(node, "texts") && field.type == "string"
            elements = jsonElements(node);
            value = vertcat(elements{:});
            return
        end
        node = jsonElements(node);
        if ~iscell(node)
            error("protobuf:json:invalidValue", "A JSON array is expected for the repeated field %s.", field.name);
        end
        nElements = numel(node);
        elements = cell(nElements, 1);
        isSkipped = false(nElements, 1);
        for idxElement = 1:nElements
            [elements{idxElement}, isSkipped(idxElement)] = singleValue(field.type, field.className, ...
                node{idxElement}, [], isIgnoringUnknown, closedEnumName(field));
        end
        elements = elements(~isSkipped);
        if field.type == "bytes"
            value = elements;
        elseif isempty(elements)
            value = current;
        else
            value = vertcat(elements{:});
        end
    else
        value = singleValue(field.type, field.className, node, current, isIgnoringUnknown, closedEnumName(field));
    end
end

function [value, isSkipped] = singleValue(type, className, node, current, isIgnoringUnknown, enumName)
    %SINGLEVALUE  Value of one message or scalar from its parsed JSON value.
    %   ISSKIPPED is true for an unknown enum name or an unnamed number of a
    %   closed enum that is ignored: VALUE is then CURRENT, and an element of
    %   an array or a map is left out. ENUMNAME is the proto name of a closed
    %   enum, "" for all other types.

    arguments
        type (1,1) string
        className (1,1) string
        node
        current
        isIgnoringUnknown (1,1) logical
        enumName (1,1) string
    end

    import protogen.runtime.jsonMessageValue
    import protogen.runtime.jsonScalarValue

    isSkipped = false;
    if type == "message"
        value = jsonMessageValue(className, node, isIgnoringUnknown);
    elseif type == "enum" && isempty(node) && isa(node, "double")
        % null for google.protobuf.NullValue.
        value = int32(0);
    elseif type == "enum" && isIgnoringUnknown && isstring(node)
        try
            value = jsonScalarValue(node, type, className);
        catch exception
            if string(exception.identifier) ~= "protobuf:json:invalidValue"
                rethrow(exception);
            end
            % An unknown name of an enum leaves the field as it is.
            value = current;
            isSkipped = true;
        end
    else
        value = jsonScalarValue(node, type, className);
    end
    if enumName ~= "" && ~isSkipped && ~namedInClosedEnum(value, className, enumName, isIgnoringUnknown)
        value = current;
        isSkipped = true;
    end
end

function name = closedEnumName(field)
    %CLOSEDENUMNAME  Proto name of the closed enum of a field or of its map values; "" for others.

    arguments
        field (1,1) struct
    end

    name = "";
    if field.isClosedEnum
        name = field.typeName;
    end
end

function isNamed = namedInClosedEnum(numbers, className, enumName, isIgnoringUnknown)
    %NAMEDINCLOSEDENUM  Mark the numbers that the closed enum names; reject the others.
    %   An unnamed number throws protobuf:json:invalidValue unless
    %   ISIGNORINGUNKNOWN is set.

    arguments
        numbers int32
        className (1,1) string
        enumName (1,1) string
        isIgnoringUnknown (1,1) logical
    end

    isNamed = ismember(numbers, values(feval(className + ".values")));
    if ~all(isNamed) && ~isIgnoringUnknown
        unnamed = numbers(~isNamed);
        error("protobuf:json:invalidValue", "%d is not a value of the closed enum %s.", unnamed(1), enumName);
    end
end

function key = keyValue(text, keyType)
    %KEYVALUE  Key of a map entry from the name of its JSON member.

    arguments
        text (1,1) string
        keyType (1,1) string
    end

    import protogen.runtime.jsonScalarValue

    if keyType == "string"
        key = text;
    elseif keyType == "bool"
        if ~ismember(text, ["true", "false"])
            error("protobuf:json:invalidValue", "%s is not a valid key of a map with bool keys.", text);
        end
        key = text == "true";
    else
        key = jsonScalarValue(text, keyType, "");
    end
end
