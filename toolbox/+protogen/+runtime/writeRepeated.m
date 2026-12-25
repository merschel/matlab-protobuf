function bytes = writeRepeated(tag, elements, type)
    %WRITEREPEATED  Encode a repeated field with one tag per element.
    %
    %   bytes = writeRepeated(tag, elements, type) returns one field with TAG
    %   per element of ELEMENTS, as uint8 row. TYPE is a field type of the
    %   proto language, "enum" for enum fields. It is the counterpart of
    %   readRepeated.
    %
    %   For the TYPE "string", ELEMENTS is a string array or a cell array of
    %   text; for "bytes", it is a cell array of uint8 arrays, or one uint8
    %   array for a single element. Text that is missing throws
    %   protobuf:message:invalidValue. Numeric types are passed on to
    %   writeUnpacked; the generated code calls writePacked or writeUnpacked
    %   for them itself. Empty ELEMENTS, also [], yield no field.
    %
    %   See also protogen.runtime.readRepeated, protogen.runtime.writePacked,
    %   protogen.runtime.writeUnpacked.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        elements
        type (1,1) string
    end

    import protogen.runtime.rejectMissing
    import protogen.runtime.writeScalar
    import protogen.runtime.writeUnpacked

    if isempty(elements)
        bytes = zeros(1, 0, "uint8");
        return
    end
    if type ~= "string" && type ~= "bytes"
        bytes = writeUnpacked(tag, elements, type);
        return
    end
    if type == "string"
        % Before cellstr, which turns a missing string into empty text.
        rejectMissing(elements);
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
