function bytes = writeRepeated(tag, elements, type)
    %WRITEREPEATED  Encode a repeated string or bytes field.
    %
    %   bytes = writeRepeated(tag, elements, type) returns one length-delimited
    %   field with TAG per element of ELEMENTS, as uint8 row. For the TYPE
    %   "string", ELEMENTS is a string array or a cell array of text; for
    %   "bytes", it is a cell array of uint8 arrays, or one uint8 array for a
    %   single element. Empty ELEMENTS, also [], yield no field.
    %
    %   See also protogen.runtime.writeScalar, protogen.runtime.writePacked.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        elements
        type (1,1) string {mustBeMember(type, ["string", "bytes"])}
    end

    import protogen.runtime.writeScalar

    if isempty(elements)
        bytes = zeros(1, 0, "uint8");
        return
    end
    if type == "string"
        elements = cellstr(elements);
    elseif ~iscell(elements)
        elements = {elements};
    end
    nValues = numel(elements);
    parts = cell(1, nValues);
    for idxValue = 1:nValues
        parts{idxValue} = writeScalar(tag, elements{idxValue}, type);
    end
    bytes = [zeros(1, 0, "uint8"), parts{:}];
end
