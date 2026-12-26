function bytes = encodeValues(numbers, type)
    %ENCODEVALUES  Encode the values of a numeric field one after the other.
    %
    %   bytes = encodeValues(numbers, type) returns the encoding of NUMBERS for
    %   the field type TYPE without tags as uint8 row, e.g. as payload of a
    %   packed repeated field. NUMBERS are converted to the MATLAB class of TYPE
    %   first, see decodeValues; this conversion rounds and saturates like any
    %   MATLAB integer conversion. NaN, which has no integer, throws
    %   protobuf:message:invalidValue unless TYPE is "double" or "float".
    %
    %   See also protogen.runtime.decodeValues.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        numbers {mustBeNumericOrLogical}
        type (1,1) string
    end

    import protogen.runtime.encodeVarints
    import protogen.runtime.encodeZigzag
    import protogen.runtime.reinterpret
    import protogen.runtime.rejectNaN

    numbers = numbers(:);
    rejectNaN(numbers, type);
    switch type
        case {"int32", "enum"}
            bytes = encodeVarints(reinterpret(int64(int32(numbers)), "uint64"));
        case "int64"
            bytes = encodeVarints(reinterpret(int64(numbers), "uint64"));
        case "uint32"
            bytes = encodeVarints(uint64(uint32(numbers)));
        case "uint64"
            bytes = encodeVarints(uint64(numbers));
        case "sint32"
            bytes = encodeVarints(encodeZigzag(int64(int32(numbers))));
        case "sint64"
            bytes = encodeVarints(encodeZigzag(int64(numbers)));
        case "bool"
            bytes = encodeVarints(uint64(numbers ~= 0));
        case "fixed64"
            bytes = reinterpret(uint64(numbers), "uint8");
        case "sfixed64"
            bytes = reinterpret(int64(numbers), "uint8");
        case "double"
            bytes = reinterpret(double(numbers), "uint8");
        case "fixed32"
            bytes = reinterpret(uint32(numbers), "uint8");
        case "sfixed32"
            bytes = reinterpret(int32(numbers), "uint8");
        case "float"
            bytes = reinterpret(single(numbers), "uint8");
        otherwise
            error("protobuf:runtime:unknownType", "Unknown numeric field type ""%s"".", type);
    end
    bytes = reshape(bytes, 1, []);
end
