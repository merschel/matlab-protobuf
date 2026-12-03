function elements = readRepeated(bytes, idxStarts, idxEnds, wireTypes, type, isUtf8Checked)
    %READREPEATED  Decode all occurrences of a repeated field.
    %
    %   elements = readRepeated(bytes, idxStarts, idxEnds, wireTypes, type)
    %   decodes the occurrences of one field that splitFields located in the
    %   message BYTES. TYPE is the field type of the proto language, "enum" for
    %   enum fields.
    %
    %   Numeric fields are returned as column of the class listed in
    %   decodeValues. Packed and unpacked occurrences may be mixed, as the
    %   protobuf encoding allows. string fields are returned as string column,
    %   bytes fields as cell column of uint8 rows.
    %
    %   Occurrences with a wire type that does not fit TYPE are skipped. A
    %   packed occurrence that does not hold whole values throws
    %   protobuf:wire:malformed.
    %
    %   elements = readRepeated(___, isUtf8Checked) says whether a string field
    %   rejects bytes that are no valid UTF-8 (true, the default) or replaces
    %   them, see readText.
    %
    %   See also protogen.runtime.splitFields, protogen.runtime.readScalar.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        idxStarts (:,1) double
        idxEnds (:,1) double
        wireTypes (:,1) double
        type (1,1) string
        isUtf8Checked (1,1) logical = true
    end

    import protogen.runtime.decodeValues
    import protogen.runtime.gatherBytes
    import protogen.runtime.readText
    import protogen.runtime.wireTypeOf

    if type == "string" || type == "bytes"
        isUsable = wireTypes == 2;
        idxStarts = idxStarts(isUsable);
        idxEnds = idxEnds(isUsable);
        nValues = numel(idxStarts);
        if type == "string"
            elements = strings(nValues, 1);
            for idxValue = 1:nValues
                elements(idxValue) = readText(bytes(idxStarts(idxValue):idxEnds(idxValue)), isUtf8Checked);
            end
        else
            elements = cell(nValues, 1);
            for idxValue = 1:nValues
                elements{idxValue} = bytes(idxStarts(idxValue):idxEnds(idxValue));
            end
        end
        return
    end

    % The payload of a packed occurrence has the same layout as unpacked values
    % without their tags, so all occurrences can be decoded in one go.
    ownWireType = wireTypeOf(type);
    isUsable = wireTypes == ownWireType | wireTypes == 2;
    idxStarts = idxStarts(isUsable);
    idxEnds = idxEnds(isUsable);
    % Every packed occurrence must hold whole values of its own. Decoded as one
    % stream, a payload that ends within a value would otherwise be completed
    % by the first bytes of the next occurrence and go unnoticed.
    isPacked = wireTypes(isUsable) == 2 & idxEnds >= idxStarts;
    if ownWireType == 0
        isBroken = bytes(idxEnds(isPacked)) >= 128;
    else
        nBytesPerValue = 4 + 4 * (ownWireType == 1);
        isBroken = mod(idxEnds(isPacked) - idxStarts(isPacked) + 1, nBytesPerValue) ~= 0;
    end
    if any(isBroken)
        error("protobuf:wire:malformed", "A packed field ends within a value.");
    end
    elements = decodeValues(gatherBytes(bytes, idxStarts, idxEnds), type);
end
