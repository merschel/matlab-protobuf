function [numbers, wireTypes, idxStarts, idxEnds, idxTags] = splitFields(bytes)
    %SPLITFIELDS  Locate the fields of an encoded protobuf message.
    %
    %   [numbers, wireTypes, idxStarts, idxEnds, idxTags] = splitFields(bytes)
    %   walks once over the encoded message BYTES and returns one entry per
    %   field in the order of the wire, as double columns:
    %     numbers    field numbers
    %     wireTypes  wire types: 0 varint, 1 64-bit, 2 length-delimited,
    %                3 group, 5 32-bit
    %     idxStarts  one-based index of the first byte of the value
    %     idxEnds    one-based index of the last byte of the value
    %     idxTags    one-based index of the first byte of the tag
    %
    %   The value of a length-delimited field is its payload without the length
    %   prefix, the value of a group is everything between its start tag and
    %   its end tag. idxEnds is idxStarts-1 for an empty value. Nested messages
    %   and groups are not entered.
    %
    %   A field ends where the tag of the next field starts, which matters for
    %   groups: their end tag follows idxEnds.
    %
    %   Truncated or malformed input throws protobuf:wire:malformed. That
    %   includes field numbers beyond 536870911, the largest that the encoding
    %   allows, and groups that are nested deeper than 100 levels, the limit
    %   of other implementations.
    %
    %   See also protogen.runtime.collectUnknown.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
    end

    nBytes = numel(bytes);
    % Every field takes at least two bytes. The capacity is doubled on demand,
    % because a message with large payloads has far fewer fields than that.
    capacity = min(64, floor(nBytes / 2) + 1);
    numbers = zeros(capacity, 1);
    wireTypes = zeros(capacity, 1);
    idxStarts = zeros(capacity, 1);
    idxEnds = zeros(capacity, 1);
    idxTags = zeros(capacity, 1);
    nFields = 0;
    idxByte = 1;

    while idxByte <= nBytes
        idxTag = idxByte;
        [tag, idxByte] = readVarint(bytes, idxByte, nBytes, 5);
        wireType = mod(tag, 8);
        number = floor(tag / 8);
        if number < 1 || number > 536870911
            error("protobuf:wire:malformed", "The field number %d is not allowed.", number);
        end
        if wireType == 4
            error("protobuf:wire:malformed", "The group %d ends without having started.", number);
        end
        [idxStart, idxEnd, idxByte] = skipValue(bytes, idxByte, nBytes, number, wireType, 1);

        nFields = nFields + 1;
        if nFields > capacity
            capacity = 2 * capacity;
            numbers(capacity) = 0;
            wireTypes(capacity) = 0;
            idxStarts(capacity) = 0;
            idxEnds(capacity) = 0;
            idxTags(capacity) = 0;
        end
        numbers(nFields) = number;
        wireTypes(nFields) = wireType;
        idxStarts(nFields) = idxStart;
        idxEnds(nFields) = idxEnd;
        idxTags(nFields) = idxTag;
    end

    numbers = numbers(1:nFields);
    wireTypes = wireTypes(1:nFields);
    idxStarts = idxStarts(1:nFields);
    idxEnds = idxEnds(1:nFields);
    idxTags = idxTags(1:nFields);
end

function [idxStart, idxEnd, idxByte] = skipValue(bytes, idxByte, nBytes, number, wireType, nLevels)
    %SKIPVALUE  Skip the value of a field whose tag was read.
    %   IDXBYTE is the index behind the tag. Returns the indices of the first
    %   and the last byte of the value and the index behind the field.
    %   NLEVELS counts the groups that enclose the value, plus one.

    arguments
        bytes (1,:) uint8
        idxByte (1,1) double
        nBytes (1,1) double
        number (1,1) double
        wireType (1,1) double
        nLevels (1,1) double
    end

    idxStart = idxByte;
    switch wireType
        case 0
            [~, idxByte] = readVarint(bytes, idxByte, nBytes);
            idxEnd = idxByte - 1;
        case 1
            idxByte = idxByte + 8;
            idxEnd = idxByte - 1;
        case 2
            [nPayload, idxByte] = readVarint(bytes, idxByte, nBytes);
            idxStart = idxByte;
            idxByte = idxByte + nPayload;
            idxEnd = idxByte - 1;
        case 3
            % Skip the fields of the group up to its end tag. Without a limit,
            % deeply nested groups would exhaust the stack of MATLAB.
            if nLevels > 100
                error("protobuf:wire:malformed", "Groups are nested deeper than 100 levels.");
            end
            while true
                idxInnerTag = idxByte;
                [tag, idxByte] = readVarint(bytes, idxByte, nBytes, 5);
                innerWireType = mod(tag, 8);
                innerNumber = floor(tag / 8);
                if innerWireType == 4
                    if innerNumber ~= number
                        error("protobuf:wire:malformed", ...
                            "The group %d is closed by the end tag of group %d.", number, innerNumber);
                    end
                    idxEnd = idxInnerTag - 1;
                    break
                end
                if innerNumber < 1 || innerNumber > 536870911
                    error("protobuf:wire:malformed", "The field number %d is not allowed.", innerNumber);
                end
                [~, ~, idxByte] = skipValue(bytes, idxByte, nBytes, innerNumber, innerWireType, nLevels + 1);
            end
        case 5
            idxByte = idxByte + 4;
            idxEnd = idxByte - 1;
        otherwise
            error("protobuf:wire:malformed", ...
                "The wire type %d of field %d does not exist.", wireType, number);
    end
    if idxByte - 1 > nBytes
        error("protobuf:wire:malformed", "The message ends within field %d.", number);
    end
end

function [value, idxByte] = readVarint(bytes, idxByte, nBytes, nMax)
    %READVARINT  Read one varint as double and return the index behind it.
    %   Valid tags and lengths stay far below 2^53, so a double holds them
    %   exactly; larger ones are rejected by their callers or as truncated.
    %   NMAX is the number of bytes that the varint may take: 10 for a value
    %   of 64 bits, 5 for a tag, which has 32 bits. A tag that is padded to
    %   more bytes is rejected, as the other implementations do.

    arguments
        bytes (1,:) uint8
        idxByte (1,1) double
        nBytes (1,1) double
        nMax (1,1) double = 10
    end

    value = 0;
    weight = 1;
    for nRead = 1:nMax
        if idxByte > nBytes
            error("protobuf:wire:malformed", "The message ends within a varint.");
        end
        byte = double(bytes(idxByte));
        idxByte = idxByte + 1;
        if byte < 128
            value = value + byte * weight;
            return
        end
        value = value + (byte - 128) * weight;
        weight = weight * 128;
    end
    error("protobuf:wire:malformed", "A varint is longer than %d bytes.", nRead);
end
