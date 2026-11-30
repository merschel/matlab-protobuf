function values = readRepeated(bytes, idxStarts, idxEnds, wireTypes, type)
    %READREPEATED  Decode all occurrences of a repeated field.
    %
    %   values = readRepeated(bytes, idxStarts, idxEnds, wireTypes, type)
    %   decodes the occurrences of one field that splitFields located in the
    %   message BYTES. TYPE is the field type of the proto language, "enum" for
    %   enum fields.
    %
    %   Numeric fields are returned as column of the class listed in
    %   decodeValues. Packed and unpacked occurrences may be mixed, as the
    %   protobuf encoding allows. string fields are returned as string column,
    %   bytes fields as cell column of uint8 rows.
    %
    %   Occurrences with a wire type that does not fit TYPE are skipped, like
    %   unknown fields.
    %
    %   See also protogen.runtime.splitFields, protogen.runtime.readScalar.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        idxStarts (:,1) double
        idxEnds (:,1) double
        wireTypes (:,1) double
        type (1,1) string
    end

    import protogen.runtime.decodeValues
    import protogen.runtime.gatherBytes
    import protogen.runtime.wireTypeOf

    if type == "string" || type == "bytes"
        isUsable = wireTypes == 2;
        idxStarts = idxStarts(isUsable);
        idxEnds = idxEnds(isUsable);
        nValues = numel(idxStarts);
        if type == "string"
            values = strings(nValues, 1);
            for idxValue = 1:nValues
                values(idxValue) = native2unicode(bytes(idxStarts(idxValue):idxEnds(idxValue)), "UTF-8");
            end
        else
            values = cell(nValues, 1);
            for idxValue = 1:nValues
                values{idxValue} = bytes(idxStarts(idxValue):idxEnds(idxValue));
            end
        end
        return
    end

    % The payload of a packed occurrence has the same layout as unpacked values
    % without their tags, so all occurrences can be decoded in one go.
    isUsable = wireTypes == wireTypeOf(type) | wireTypes == 2;
    values = decodeValues(gatherBytes(bytes, idxStarts(isUsable), idxEnds(isUsable)), type);
end
