function value = readScalar(current, bytes, idxStart, idxEnd, wireType, type)
    %READSCALAR  Decode one occurrence of a singular field.
    %
    %   value = readScalar(current, bytes, idxStart, idxEnd, wireType, type)
    %   decodes the occurrence of a field that splitFields located in the
    %   message BYTES. TYPE is the field type of the proto language, "enum" for
    %   enum fields. Numeric fields are returned with the class listed in
    %   decodeValues, string fields as string scalar and bytes fields as uint8
    %   row.
    %
    %   CURRENT is returned if the wire type does not fit TYPE. The generated
    %   code does not pass such an occurrence: it keeps it with the unknown
    %   fields, like a field that the schema does not have.
    %
    %   See also protogen.runtime.splitFields, protogen.runtime.readRepeated.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        current
        bytes (1,:) uint8
        idxStart (1,1) double
        idxEnd (1,1) double
        wireType (1,1) double
        type (1,1) string
    end

    import protogen.runtime.decodeValues
    import protogen.runtime.wireTypeOf

    value = current;
    if type == "string"
        if wireType == 2
            value = string(native2unicode(bytes(idxStart:idxEnd), "UTF-8"));
        end
    elseif type == "bytes"
        if wireType == 2
            value = bytes(idxStart:idxEnd);
        end
    elseif wireType == wireTypeOf(type)
        value = decodeValues(bytes(idxStart:idxEnd), type);
    end
end
