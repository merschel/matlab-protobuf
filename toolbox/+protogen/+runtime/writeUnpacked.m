function bytes = writeUnpacked(tag, values, type)
    %WRITEUNPACKED  Encode a repeated numeric field without packing.
    %
    %   bytes = writeUnpacked(tag, values, type) returns the encoded TAG
    %   followed by one value, for every element of VALUES, as uint8 row. This
    %   form is only used for fields that are declared with [packed = false].
    %
    %   See also protogen.runtime.writePacked.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        values {mustBeNumericOrLogical}
        type (1,1) string
    end

    import protogen.runtime.encodeValues

    nValues = numel(values);
    parts = cell(1, nValues);
    for idxValue = 1:nValues
        parts{idxValue} = [tag, encodeValues(values(idxValue), type)];
    end
    bytes = [zeros(1, 0, "uint8"), parts{:}];
end
