function rejectNaN(numbers, type)
    %REJECTNAN  Reject NaN in an integer, bool or enum field.
    %
    %   rejectNaN(numbers, type) throws protobuf:message:invalidValue if an
    %   element of NUMBERS, the values of a field of the type TYPE of the proto
    %   language, is NaN and TYPE is an integer type, "bool" or "enum". These
    %   types have no such value. MATLAB converts NaN to the integer 0, and
    %   writing that would hide that something is missing.
    %
    %   All other types pass, as NaN is a value of "double" and "float".
    %
    %   See also protogen.runtime.rejectMissing, protogen.runtime.encodeValues.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        numbers
        type (1,1) string
    end

    if isfloat(numbers) && any(isnan(numbers), "all") && ~ismember(type, ["double", "float", "string", "bytes"])
        error("protobuf:message:invalidValue", "A field of the type %s cannot hold NaN.", type);
    end
end
