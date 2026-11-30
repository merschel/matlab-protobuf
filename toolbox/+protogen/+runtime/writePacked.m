function bytes = writePacked(tag, values, type)
    %WRITEPACKED  Encode a repeated numeric field in packed form.
    %
    %   bytes = writePacked(tag, values, type) returns the encoded TAG, the
    %   length of the payload and the VALUES one after the other, as uint8 row.
    %   TAG must carry the wire type 2. An empty field is not written at all,
    %   so the result is empty then.
    %
    %   See also protogen.runtime.writeScalar, protogen.runtime.writeRepeated.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        values {mustBeNumericOrLogical}
        type (1,1) string
    end

    import protogen.runtime.encodeValues
    import protogen.runtime.writeDelimited

    if isempty(values)
        bytes = zeros(1, 0, "uint8");
    else
        bytes = writeDelimited(tag, encodeValues(values, type));
    end
end
