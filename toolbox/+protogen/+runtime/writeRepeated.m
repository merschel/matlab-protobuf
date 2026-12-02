function bytes = writeRepeated(tag, values, type)
    %WRITEREPEATED  Encode a repeated string or bytes field.
    %
    %   bytes = writeRepeated(tag, values, type) returns one length-delimited
    %   field with TAG per element of VALUES, as uint8 row. For the TYPE
    %   "string", VALUES is a string array or a cell array of text; for
    %   "bytes", it is a cell array of uint8 arrays, or one uint8 array for a
    %   single element. Empty VALUES, also [], yield no field.
    %
    %   See also protogen.runtime.writeScalar, protogen.runtime.writePacked.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        values
        type (1,1) string {mustBeMember(type, ["string", "bytes"])}
    end

    import protogen.runtime.writeScalar

    if isempty(values)
        bytes = zeros(1, 0, "uint8");
        return
    end
    if type == "string"
        values = cellstr(values);
    elseif ~iscell(values)
        values = {values};
    end
    nValues = numel(values);
    parts = cell(1, nValues);
    for idxValue = 1:nValues
        parts{idxValue} = writeScalar(tag, values{idxValue}, type);
    end
    bytes = [zeros(1, 0, "uint8"), parts{:}];
end
