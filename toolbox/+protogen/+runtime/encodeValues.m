function bytes = encodeValues(values, type)
    %ENCODEVALUES  Encode the values of a numeric field one after the other.
    %
    %   bytes = encodeValues(values, type) returns the encoding of VALUES for
    %   the field type TYPE without tags as uint8 row, e.g. as payload of a
    %   packed repeated field. VALUES are converted to the MATLAB class of TYPE
    %   first, see decodeValues; this conversion rounds and saturates like any
    %   MATLAB integer conversion.
    %
    %   See also protogen.runtime.decodeValues.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        values {mustBeNumericOrLogical}
        type (1,1) string
    end

    import protogen.runtime.encodeVarints
    import protogen.runtime.encodeZigzag

    values = values(:);
    switch type
        case {"int32", "enum"}
            bytes = encodeVarints(reinterpret(int64(int32(values)), "uint64"));
        case "int64"
            bytes = encodeVarints(reinterpret(int64(values), "uint64"));
        case "uint32"
            bytes = encodeVarints(uint64(uint32(values)));
        case "uint64"
            bytes = encodeVarints(uint64(values));
        case "sint32"
            bytes = encodeVarints(encodeZigzag(int64(int32(values))));
        case "sint64"
            bytes = encodeVarints(encodeZigzag(int64(values)));
        case "bool"
            bytes = encodeVarints(uint64(values ~= 0));
        case "fixed64"
            bytes = reinterpret(uint64(values), "uint8");
        case "sfixed64"
            bytes = reinterpret(int64(values), "uint8");
        case "double"
            bytes = reinterpret(double(values), "uint8");
        case "fixed32"
            bytes = reinterpret(uint32(values), "uint8");
        case "sfixed32"
            bytes = reinterpret(int32(values), "uint8");
        case "float"
            bytes = reinterpret(single(values), "uint8");
        otherwise
            error("protobuf:runtime:unknownType", "Unknown numeric field type ""%s"".", type);
    end
    bytes = reshape(bytes, 1, []);
end

function converted = reinterpret(source, className)
    %REINTERPRET  typecast of a column, which also handles empty input.

    arguments
        source (:,1)
        className (1,1) string
    end

    if isempty(source)
        converted = zeros(0, 1, className);
    else
        converted = typecast(source, className);
    end
end
