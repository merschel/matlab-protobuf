function message = randomMessage(className, stream, nLevels)
    %RANDOMMESSAGE  Valid message with random fields at the limits of their types.
    %
    %   message = fuzz.randomMessage(className, stream) returns a message of
    %   the generated class CLASSNAME. About two thirds of its fields are set,
    %   at most one member of every oneof, with values that are drawn from
    %   the limits of each type: the largest and smallest numbers, -0, NaN
    %   and infinity, integers beyond 2^53, text with quotes, control
    %   characters and characters beyond U+FFFF, empty text and bytes, and
    %   numbers that an open enum does not name. Repeated fields get up to
    %   three elements, maps up to three entries. Embedded messages are
    %   filled the same way down to four levels. STREAM is the RandStream
    %   that decides.
    %
    %   The well-known types that JSON writes in a form of its own get values
    %   that have such a form, e.g. a Timestamp in the years 0001 to 9999.
    %   A required field may stay unset; see fuzz.checkRoundTrip.
    %
    %   message = fuzz.randomMessage(className, stream, nLevels) names the
    %   level of the message, 1 for the outermost one (default).
    %
    %   See also fuzz.checkRoundTrip.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        stream (1,1) RandStream
        nLevels (1,1) double = 1
    end

    info = feval(className + ".schema");
    message = feval(className + ".new");
    if startsWith(info.fullName, "google.protobuf.")
        [isSpecial, message] = wellKnownMessage(extractAfter(info.fullName, "google.protobuf."), message, info, ...
            stream, nLevels);
        if isSpecial
            return
        end
    end
    nFields = numel(info.fields);
    isOneofSet = false(nFields, 1);
    oneofs = [info.fields.oneof, strings(1, 0)];
    for idxField = 1:nFields
        field = info.fields(idxField);
        isSameOneof = oneofs == field.oneof & field.oneof ~= "";
        isTooDeep = nLevels >= 4 && (field.type == "message" || field.valueType == "message");
        if rand(stream) < 0.35 || any(isOneofSet(isSameOneof)) || isTooDeep
            continue
        end
        isOneofSet(idxField) = true;
        if field.isMap
            map = message.(field.name);
            for idxEntry = 1:randi(stream, 3)
                key = scalarValue(field.keyType, "", "", false, stream);
                value = fieldValue(field.valueType, field, stream, nLevels);
                if field.valueType == "bytes"
                    % A dictionary needs values of one size.
                    value = {value};
                end
                map(key) = value;
            end
            message.(field.name) = map;
        elseif field.isRepeated
            nItems = randi(stream, 4) - 1;
            items = cell(nItems, 1);
            for idxItem = 1:nItems
                items{idxItem} = fieldValue(field.type, field, stream, nLevels);
            end
            if field.type == "bytes"
                message.(field.name) = items;
            elseif nItems > 0
                message.(field.name) = vertcat(items{:});
            end
        else
            message.(field.name) = fieldValue(field.type, field, stream, nLevels);
        end
    end
end

function value = fieldValue(type, field, stream, nLevels)
    %FIELDVALUE  Random value of a field, of an element or of a map value.

    arguments
        type (1,1) string
        field (1,1) struct
        stream (1,1) RandStream
        nLevels (1,1) double
    end

    import fuzz.randomMessage

    if type == "message"
        value = randomMessage(field.className, stream, nLevels + 1);
    else
        value = scalarValue(type, field.className, field.typeName, field.isClosedEnum, stream);
    end
end

function value = scalarValue(type, className, typeName, isClosedEnum, stream)
    %SCALARVALUE  Random value of a scalar type, drawn from its limits.

    arguments
        type (1,1) string
        className (1,1) string
        typeName (1,1) string
        isClosedEnum (1,1) logical
        stream (1,1) RandStream
    end

    pick = @(pool) pool(randi(stream, numel(pool)));
    switch type
        case "double"
            value = pick([0, -0, 1.5, -1e308, realmax, realmin, 5e-324, NaN, Inf, -Inf, pi, 1e22, 0.1, -123456789.125]);
        case "float"
            value = pick(single([0, -0, 1.5, realmax("single"), realmin("single"), 1e-45, NaN, Inf, -Inf, 0.1, ...
                16777217, -3.3e38]));
        case {"int32", "sint32", "sfixed32"}
            value = pick([int32(0), 1, -1, intmin("int32"), intmax("int32"), 127, -128, 300]);
        case {"int64", "sint64", "sfixed64"}
            % 2^53 + 1 is the first integer that a double cannot hold.
            value = pick([int64(0), 1, -1, intmin("int64"), intmax("int64"), int64(9007199254740993), ...
                -int64(9007199254740993)]);
        case {"uint32", "fixed32"}
            value = pick([uint32(0), 1, intmax("uint32"), 2147483648]);
        case {"uint64", "fixed64"}
            value = pick([uint64(0), 1, intmax("uint64"), uint64(9007199254740993), bitshift(uint64(1), 63)]);
        case "bool"
            value = rand(stream) < 0.5;
        case "string"
            % Among them a character beyond U+FFFF, control characters, the
            % line separator U+2028 and text that looks like other JSON.
            value = pick(["", "a", "ä世" + string(char([55357 56833])), """quote\back/slash", ...
                string(char([9 10 13 1 31])), string(char(127)), string(char(8232)), "</script>", "[x]", " lead ", ...
                string(repmat('x', 1, 300)), string(char(0)), "1e5", "null"]);
        case "bytes"
            pools = {zeros(1, 0, "uint8"), uint8(0), uint8([255 254 253]), ...
                uint8(randi(stream, 256, 1, randi(stream, 40)) - 1)};
            value = pools{randi(stream, numel(pools))};
        case "enum"
            if typeName == "google.protobuf.NullValue"
                value = int32(0);
                return
            end
            named = int32(values(feval(className + ".values")));
            if isClosedEnum || rand(stream) < 0.7
                value = pick(named);
            else
                value = pick(int32([77, -5, 2147483647]));
            end
        otherwise
            error("fuzz:randomMessage:unknownType", "There are no random values for the type %s.", type);
    end
end

function [isSpecial, message] = wellKnownMessage(kind, message, info, stream, nLevels)
    %WELLKNOWNMESSAGE  Random message of a type that JSON writes in a form of its own.
    %   KIND is the name of the type without google.protobuf. ISSPECIAL is
    %   false for all other types, e.g. the wrappers, which are filled like
    %   ordinary messages.

    arguments
        kind (1,1) string
        message (1,1) struct
        info (1,1) struct
        stream (1,1) RandStream
        nLevels (1,1) double
    end

    import fuzz.randomMessage

    isSpecial = true;
    pick = @(pool) pool(randi(stream, numel(pool)));
    switch kind
        case "Timestamp"
            % The first and the last second of the years 0001 to 9999 among them.
            message.seconds = pick([int64(0), -62135596800, 253402300799, 1700000000, -1]);
            message.nanos = pick(int32([0, 1, 999999999, 120000000]));
        case "Duration"
            % Seconds and nanoseconds have the same sign; about 10000 years at most.
            direction = pick([-1, 1]);
            message.seconds = int64(direction) * pick([int64(0), 1, 315576000000, 12345]);
            message.nanos = int32(direction) * pick(int32([0, 1, 999999999, 500000000]));
        case "FieldMask"
            paths = ["a"; "user.display_name"; "a_b.c_d"; "x"];
            message.paths = paths(randperm(stream, numel(paths), randi(stream, numel(paths) + 1) - 1));
        case "Value"
            % A Value without a kind would be read back as null.
            kinds = ["null_value", "number_value", "string_value", "bool_value", "struct_value", "list_value"];
            if nLevels >= 4
                kinds = kinds(1:4);
            end
            name = pick(kinds);
            switch name
                case "null_value"
                    message.null_value = int32(0);
                case "number_value"
                    % JSON has no NaN and no infinity for a Value.
                    message.number_value = pick([0, -0, 1.5, -1e308, realmax, 5e-324, 1e22, 0.1]);
                case "string_value"
                    message.string_value = scalarValue("string", "", "", false, stream);
                case "bool_value"
                    message.bool_value = rand(stream) < 0.5;
                otherwise
                    field = info.fields([info.fields.name] == name);
                    message.(name) = randomMessage(field.className, stream, nLevels + 1);
            end
        case "Any"
            % Empty, or a Duration, whose class every schema with Any can have.
            if rand(stream) < 0.5 && ~isempty(which("google.protobuf.Duration"))
                packed = randomMessage("google.protobuf.Duration", stream, nLevels + 1);
                message.type_url = "type.googleapis.com/google.protobuf.Duration";
                message.value = google.protobuf.Duration.encode(packed);
            end
        otherwise
            isSpecial = false;
    end
end
