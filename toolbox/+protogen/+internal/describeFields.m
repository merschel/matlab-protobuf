function fields = describeFields(type, types)
    %DESCRIBEFIELDS  Everything the code emitters need to know about the fields of a message.
    %
    %   fields = describeFields(type, types) returns a column struct array with
    %   one element per field of the message TYPE, sorted by field number:
    %
    %     name           field name of the MATLAB struct
    %     protoName      field name of the proto file
    %     jsonName       field name of the JSON mapping
    %     number         field number
    %     type           type of the proto language, "message" or "enum"
    %     isRepeated     true for repeated fields, also for map fields
    %     isMessage      true for message fields
    %     isNumeric      true for numeric, bool and enum fields
    %     isPacked       true for repeated numeric fields in packed encoding
    %     isDelimited    true for message fields in group encoding
    %     isRequired     true for fields that must be set (proto2 required)
    %     hasPresence    true if an unset field is [] (fields with explicit
    %                    presence, members of a oneof, message fields; never
    %                    the key or a scalar value of a map entry)
    %     idxOneof       one-based index of the oneof of the message, or []
    %     oneofName      name of that oneof, or ""
    %     className      MATLAB class of a message or enum field with its
    %                    namespace, else ""
    %     typeName       full proto name of a message or enum field, else ""
    %     isClosedEnum   true for fields of an enum that only accepts its values
    %     enumNumbers    numbers of a closed enum as int32 row
    %     isUtf8Checked  true for string fields that reject invalid UTF-8
    %                    (feature utf8_validation = VERIFY)
    %     isMap          true for map fields
    %     keyType        type of the keys of a map field, else ""
    %     valueField     description of the value field of a map entry, or []
    %     isAlwaysWritten  true for the key and value of a map entry, which
    %                    are written even at their default value
    %     wireTypes      wire types that a reader accepts for the field as row:
    %                    one, or two for repeated numeric fields, which may
    %                    arrive packed (2) or with one tag per value
    %     tag            encoded tag as uint8 row
    %     endTag         encoded end tag of a group as uint8 row, else empty
    %     default        MATLAB expression of the value that the field of a
    %                    new message holds: [] for a field with presence
    %     schemaDefault  MATLAB expression of the value that an unset field
    %                    stands for: the default of the schema for a scalar
    %                    field, the zero of its type if the schema names
    %                    none, and [] for message, repeated and map fields
    %     description    type as shown in the help text
    %
    %   TYPES is the list of all types, see collectTypes. Presence, packing,
    %   group encoding and closed enums follow from the features of the file,
    %   see fileFeatures, and from the legacy syntax of proto2 and proto3
    %   (required, group, [packed], optional).

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        type (1,1) struct
        types (:,1) struct
    end

    import protogen.internal.resolveFeatures
    import protogen.internal.valueOr

    % Names of FieldDescriptorProto.Type in the order of their numbers 1..18.
    typesByNumber = ["double", "float", "int64", "uint64", "int32", "fixed64", "fixed32", "bool", ...
        "string", "group", "message", "bytes", "uint32", "enum", "sfixed32", "sfixed64", "sint32", "sint64"];
    % Classes of the MATLAB values per field type of the proto language.
    fieldClasses = dictionary( ...
        ["double", "float", "int32", "sint32", "sfixed32", "int64", "sint64", "sfixed64", ...
        "uint32", "fixed32", "uint64", "fixed64", "bool", "enum", "string", "bytes", "message"], ...
        ["double", "single", "int32", "int32", "int32", "int64", "int64", "int64", ...
        "uint32", "uint32", "uint64", "uint64", "logical", "int32", "string", "uint8", "struct"]);

    descriptors = valueOr(type.descriptor, "field", struct.empty(0, 1));
    oneofs = valueOr(type.descriptor, "oneof_decl", struct.empty(0, 1));
    nFields = numel(descriptors);
    template = fieldTemplate(type.isMapEntry);
    fields = repmat(template, nFields, 1);
    for idxField = 1:nFields
        descriptor = descriptors(idxField);
        field = template;
        field.protoName = descriptor.name;
        field.name = structFieldName(descriptor.name, type.protoName);
        field.jsonName = valueOr(descriptor, "json_name", descriptor.name);
        field.number = double(descriptor.number);
        field.type = typesByNumber(double(descriptor.type));
        field.isRepeated = double(valueOr(descriptor, "label", int32(1))) == 3;

        % A proto3 optional field sits in a oneof of its own that only exists
        % in the descriptor; it is treated as field with presence instead.
        idxOneof = valueOr(descriptor, "oneof_index", []);
        features = type.features;
        if ~isempty(idxOneof) && ~valueOr(descriptor, "proto3_optional", false)
            field.idxOneof = double(idxOneof) + 1;
            field.oneofName = oneofs(field.idxOneof).name;
            features = resolveFeatures(features, valueOr(oneofs(field.idxOneof), "options", []));
        end
        features = resolveFeatures(features, valueOr(descriptor, "options", []));

        isGroup = field.type == "group";
        if isGroup
            field.type = "message";
        end
        field.isMessage = field.type == "message";
        field.isNumeric = ~ismember(field.type, ["message", "string", "bytes"]);
        [field, declaredNames, declaredNumbers] = referToType(field, descriptor.type_name, types);
        field = applyFeatures(field, descriptor, features, type.isMapEntry, isGroup);
        field = addTags(field);

        fieldClass = fieldClasses(field.type);
        field.default = defaultOf(field, fieldClass, fieldClasses);
        defaultText = valueOr(descriptor, "default_value", "");
        field.schemaDefault = schemaDefaultOf(field, fieldClass, defaultText, declaredNames, declaredNumbers, ...
            type.protoName);
        field.description = typeDescription(field, fieldClass, defaultText);
        fields(idxField) = field;
    end
    requireDistinctNames(fields, type.protoName);

    [~, idxSorted] = sort([fields.number]);
    fields = fields(idxSorted);
end

function template = fieldTemplate(isMapEntry)
    %FIELDTEMPLATE  Description of a field before anything is known about it.

    arguments
        isMapEntry (1,1) logical
    end

    template = struct("name", "", "protoName", "", "jsonName", "", "number", 0, "type", "", ...
        "isRepeated", false, "isMessage", false, "isNumeric", false, "isPacked", false, ...
        "isDelimited", false, "isRequired", false, "hasPresence", false, "idxOneof", [], ...
        "oneofName", "", "className", "", "typeName", "", "isClosedEnum", false, ...
        "enumNumbers", zeros(1, 0, "int32"), "isMap", false, "keyType", "", "valueField", [], ...
        "isAlwaysWritten", isMapEntry, "wireTypes", zeros(1, 0), "isUtf8Checked", false, ...
        "tag", zeros(1, 0, "uint8"), "endTag", zeros(1, 0, "uint8"), "default", "", "schemaDefault", "[]", ...
        "description", "");
end

function name = structFieldName(protoName, messageName)
    %STRUCTFIELDNAME  Name of the MATLAB struct field for a field of the proto file.

    arguments
        protoName (1,1) string
        messageName (1,1) string
    end

    name = protoName;
    if isvarname(name)
        return
    end
    % The limit is the one of the MATLAB that generates the code: 63 before
    % R2025a, 2048 since then. Two characters are kept for the "x" and the
    % underscore below, because makeValidName cuts a name that is too long.
    if strlength(name) + 2 > namelengthmax
        error("protogen:generate:invalidName", ...
            "The name of the field %s of %s is too long for a field of a struct in this release of MATLAB " ...
            + "(%d characters).", protoName, messageName, namelengthmax);
    end
    % Names that MATLAB cannot use as field name: keywords, e.g. end, get an
    % underscore, and names with a leading underscore also an "x" in front.
    name = string(matlab.lang.makeValidName(protoName + "_"));
end

function [field, declaredNames, declaredNumbers] = referToType(field, typeName, types)
    %REFERTOTYPE  Add what follows from the message or enum that a field refers to.
    %   TYPENAME is type_name of the descriptor, [] for a field of another type.
    %   DECLAREDNAMES and DECLAREDNUMBERS are the values of an enum in the order
    %   of the schema, whose first value is the default; else they are empty.

    arguments
        field (1,1) struct
        typeName
        types (:,1) struct
    end

    import protogen.internal.describeFields
    import protogen.internal.valueOr

    declaredNames = strings(1, 0);
    declaredNumbers = zeros(1, 0, "int32");
    if ~(field.isMessage || field.type == "enum")
        return
    end
    field.typeName = typeName;
    idxType = find([types.fullName] == field.typeName, 1);
    if isempty(idxType)
        error("protogen:generate:unknownType", ...
            "The type %s of the field %s is not in the descriptor set.", ...
            field.typeName, field.protoName);
    end
    referenced = types(idxType);
    field.className = referenced.className;
    if field.type == "enum"
        field.isClosedEnum = referenced.features.enum_type == 2;
        enumValues = valueOr(referenced.descriptor, "value", struct.empty(0, 1));
        field.enumNumbers = unique(reshape([enumValues.number], 1, []));
        declaredNames = reshape([enumValues.name, strings(1, 0)], 1, []);
        declaredNumbers = reshape([enumValues.number, zeros(1, 0, "int32")], 1, []);
    elseif referenced.isMapEntry
        % The entry message of a map field is described like any other message.
        entryFields = describeFields(referenced, types);
        field.isMap = true;
        field.keyType = entryFields(1).type;
        field.valueField = entryFields(2);
    end
end

function field = applyFeatures(field, descriptor, features, isMapEntry, isGroup)
    %APPLYFEATURES  Presence, group encoding, UTF-8 check and packing of a field.
    %   FEATURES are those of the field. In proto2 and proto3 files, required,
    %   group, [packed] and optional say what features say in editions.

    arguments
        field (1,1) struct
        descriptor (1,1) struct
        features (1,1) struct
        isMapEntry (1,1) logical
        isGroup (1,1) logical
    end

    import protogen.internal.valueOr

    isExplicit = features.field_presence ~= 2 || valueOr(descriptor, "proto3_optional", false);
    field.isRequired = features.field_presence == 3 || double(valueOr(descriptor, "label", int32(1))) == 2;
    % Key and value of a map entry have no presence, whatever the file
    % says: an entry may omit them, and they then hold their default.
    hasScalarPresence = (isExplicit || ~isempty(field.idxOneof)) && ~isMapEntry;
    field.hasPresence = ~field.isRepeated && (field.isMessage || hasScalarPresence);
    % Neither a map field nor the value of its entries is ever a group,
    % whatever message_encoding the file or the message sets.
    field.isDelimited = field.isMessage && ~field.isMap && ~isMapEntry ...
        && (isGroup || features.message_encoding == 2);
    field.isUtf8Checked = field.type == "string" && features.utf8_validation == 2;
    isPackedByFeature = features.repeated_field_encoding == 1;
    options = valueOr(descriptor, "options", []);
    field.isPacked = field.isRepeated && field.isNumeric && valueOr(options, "packed", isPackedByFeature);
end

function field = addTags(field)
    %ADDTAGS  Wire types that a reader accepts for a field, and its encoded tags.

    arguments
        field (1,1) struct
    end

    import protogen.runtime.encodeVarints
    import protogen.runtime.wireTypeOf

    wireType = wireTypeOf(field.type);
    field.wireTypes = wireType;
    if field.isRepeated && field.isNumeric
        % Readers accept both encodings, whatever the schema declares.
        field.wireTypes = [wireType, 2];
    end
    if field.isPacked
        wireType = 2;
    elseif field.isDelimited
        wireType = 3;
        field.wireTypes = 3;
        field.endTag = encodeVarints(uint64(field.number * 8 + 4));
    end
    field.tag = encodeVarints(uint64(field.number * 8 + wireType));
end

function requireDistinctNames(fields, messageName)
    %REQUIREDISTINCTNAMES  Throw if two fields have the same name in the MATLAB struct.
    %   Renaming may give two fields the same name, e.g. end and end_.

    arguments
        fields (:,1) struct
        messageName (1,1) string
    end

    [~, idxFirst] = unique([fields.name], "stable");
    if numel(idxFirst) < numel(fields)
        idxClash = find(~ismember(1:numel(fields), idxFirst), 1);
        error("protogen:generate:nameClash", "Two fields of %s map to the field %s of the MATLAB struct.", ...
            messageName, fields(idxClash).name);
    end
end

function expression = defaultOf(field, fieldClass, fieldClasses)
    %DEFAULTOF  MATLAB expression of the default value of a field.

    arguments
        field (1,1) struct
        fieldClass (1,1) string
        fieldClasses (1,1) dictionary
    end

    if field.isMap
        % A dictionary of messages cannot be configured without a message, and
        % creating one here would not end for a message that contains itself.
        if field.valueField.isMessage
            expression = "dictionary";
        else
            valueClass = fieldClasses(field.valueField.type);
            if field.valueField.type == "bytes"
                valueClass = "cell";
            end
            expression = "dictionary(" + fieldClasses(field.keyType) + ".empty(0, 1), " ...
                + valueClass + ".empty(0, 1))";
        end
    elseif field.isRepeated
        if field.isMessage
            expression = "struct.empty(0, 1)";
        elseif field.type == "string"
            expression = "strings(0, 1)";
        elseif field.type == "bytes"
            expression = "cell(0, 1)";
        elseif fieldClass == "logical"
            expression = "false(0, 1)";
        elseif fieldClass == "double"
            expression = "zeros(0, 1)";
        else
            expression = "zeros(0, 1, """ + fieldClass + """)";
        end
    elseif field.hasPresence
        expression = "[]";
    elseif field.type == "string"
        expression = """""";
    elseif field.type == "bytes"
        expression = "zeros(1, 0, ""uint8"")";
    elseif fieldClass == "logical"
        expression = "false";
    elseif fieldClass == "double"
        expression = "0";
    else
        expression = fieldClass + "(0)";
    end
end

function expression = schemaDefaultOf(field, fieldClass, defaultText, declaredNames, declaredNumbers, messageName)
    %SCHEMADEFAULTOF  MATLAB expression of the value that an unset field stands for.
    %   DEFAULTTEXT is default_value of the descriptor, "" if the schema names
    %   no default: the text of a number, true or false, the name of an enum
    %   value, the text of a string as it is, and the bytes of a bytes field
    %   with the escapes of C. Without it, the default is the zero of the
    %   type, and for an enum its first value, DECLAREDNUMBERS(1).
    %
    %   The text comes from the schema, so it reaches the generated code only
    %   as a string literal or after it was checked to be a number.

    arguments
        field (1,1) struct
        fieldClass (1,1) string
        defaultText (1,1) string
        declaredNames (1,:) string
        declaredNumbers (1,:) int32
        messageName (1,1) string
    end

    import protogen.internal.textLiteral

    if field.isRepeated || field.isMessage
        expression = "[]";
        return
    end
    isGiven = defaultText ~= "";
    switch field.type
        case "string"
            expression = textLiteral(defaultText);
        case "bytes"
            bytes = unescapedBytes(defaultText);
            expression = "zeros(1, 0, ""uint8"")";
            if ~isempty(bytes)
                expression = "uint8([" + join(string(bytes), " ") + "])";
            end
        case "bool"
            expression = string(defaultText == "true");
        case "enum"
            number = int32(0);
            if isGiven
                number = declaredNumbers(declaredNames == defaultText);
            elseif ~isempty(declaredNumbers)
                number = declaredNumbers(1);
            end
            if isempty(number)
                error("protogen:generate:invalidDefault", ...
                    "The default %s of the field %s of %s is no value of its enum.", ...
                    defaultText, field.protoName, messageName);
            end
            expression = "int32(" + number(1) + ")";
        case {"double", "float"}
            % str2double also reads inf, -inf and nan, as protoc writes them.
            expression = "0";
            if isGiven
                expression = "str2double(" + textLiteral(defaultText) + ")";
            end
            if field.type == "float"
                expression = "single(" + expression + ")";
            end
        otherwise
            if ~isGiven
                defaultText = "0";
            elseif isempty(regexp(defaultText, "^-?[0-9]+$", "once"))
                error("protogen:generate:invalidDefault", ...
                    "The default %s of the field %s of %s is no integer.", defaultText, field.protoName, messageName);
            end
            if fieldClass == "int64"
                % A literal would pass through a double and lose digits beyond 2^53.
                expression = "sscanf(""" + defaultText + """, ""%ld"")";
            elseif fieldClass == "uint64"
                expression = "sscanf(""" + defaultText + """, ""%lu"")";
            else
                expression = fieldClass + "(" + defaultText + ")";
            end
    end
end

function bytes = unescapedBytes(text)
    %UNESCAPEDBYTES  Bytes of the default of a bytes field, which protoc writes with the escapes of C.
    %   Octal and hexadecimal escapes stand for one byte each, the others for
    %   the character that C defines; every other character stands for itself.

    arguments
        text (1,1) string
    end

    pieces = regexp(text, "\\[0-7]{1,3}|\\x[0-9a-fA-F]{1,2}|\\.|[^\\]+", "match");
    parts = cell(1, numel(pieces));
    letters = 'abfnrtv';
    codes = [7 8 12 10 13 9 11];
    for idxPiece = 1:numel(pieces)
        piece = pieces(idxPiece);
        if ~startsWith(piece, "\")
            parts{idxPiece} = unicode2native(char(piece), "UTF-8");
        elseif ~isempty(regexp(piece, "^\\[0-7]", "once"))
            parts{idxPiece} = uint8(mod(base2dec(extractAfter(piece, 1), 8), 256));
        elseif startsWith(piece, "\x")
            parts{idxPiece} = uint8(hex2dec(extractAfter(piece, 2)));
        else
            % char, because one character is compared with a list of characters.
            escaped = char(extractAfter(piece, 1));
            isLetter = letters == escaped;
            if any(isLetter)
                parts{idxPiece} = uint8(codes(isLetter));
            else
                % A quote, a question mark or the backslash itself.
                parts{idxPiece} = unicode2native(escaped, "UTF-8");
            end
        end
    end
    bytes = [zeros(1, 0, "uint8"), parts{:}];
end

function description = typeDescription(field, fieldClass, defaultText)
    %TYPEDESCRIPTION  Proto type and MATLAB representation for the help text.

    arguments
        field (1,1) struct
        fieldClass (1,1) string
        defaultText (1,1) string
    end

    import protogen.internal.commentText

    shownType = field.type;
    if field.isMessage || field.type == "enum"
        shownType = extractAfter(field.typeName, 1);
        if field.type == "enum"
            shownType = "enum " + shownType;
        end
    end
    if field.isMap
        valueType = field.valueField.type;
        if field.valueField.isMessage || valueType == "enum"
            valueType = extractAfter(field.valueField.typeName, 1);
        end
        description = "map<" + field.keyType + ", " + valueType + "> (dictionary)";
    elseif field.isRepeated
        if field.isMessage
            shape = "struct column";
        elseif field.type == "bytes"
            shape = "cell column of uint8 rows";
        else
            shape = fieldClass + " column";
        end
        description = "repeated " + shownType + " (" + shape + ")";
    else
        if field.type == "bytes"
            shape = "uint8 row";
        else
            shape = fieldClass;
        end
        if field.isRequired
            shape = shape + ", required";
        elseif field.hasPresence
            shape = shape + ", [] if not set";
        end
        if defaultText ~= ""
            % The schema default is what a reader should assume for an unset
            % field. It is any text, also one with line breaks.
            shape = shape + ", schema default " + commentText(defaultText);
        end
        description = shownType + " (" + shape + ")";
    end
end
