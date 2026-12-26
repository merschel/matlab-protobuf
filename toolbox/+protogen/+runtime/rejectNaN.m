function rejectNaN(numbers, type)
    %REJECTNAN  Reject NaN in a field that is not of a floating-point type.
    %
    %   rejectNaN(numbers, type) throws protobuf:message:invalidValue if an
    %   element of NUMBERS, the values of a field of the type TYPE of the proto
    %   language, is NaN and TYPE is an integer type, "bool", "enum" or
    %   "bytes". These types have no such value. MATLAB converts NaN to the
    %   integer 0, and writing that would hide that something is missing.
    %
    %   All other types pass, as NaN is a value of "double" and "float".
    %
    %   See also protogen.runtime.rejectMissing, protogen.runtime.encodeValues.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        numbers
        type (1,1) string
    end

    if isfloat(numbers) && any(isnan(numbers), "all") && ~ismember(type, ["double", "float", "string"])
        error("protobuf:message:invalidValue", "A field of the type %s cannot hold NaN.", type);
    end
end
