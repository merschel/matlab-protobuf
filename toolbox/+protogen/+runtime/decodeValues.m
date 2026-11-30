function values = decodeValues(bytes, type)
    %DECODEVALUES  Decode the values of a numeric field that follow each other.
    %
    %   values = decodeValues(bytes, type) decodes BYTES, which hold any number
    %   of values of the field type TYPE one after the other, e.g. the payload
    %   of a packed repeated field. The result is a column of the MATLAB class
    %   that belongs to TYPE:
    %
    %     double                      double      float                       single
    %     int32, sint32, sfixed32     int32       int64, sint64, sfixed64     int64
    %     uint32, fixed32             uint32      uint64, fixed64             uint64
    %     bool                        logical     enum                        int32
    %
    %   Fixed-width values are read as little-endian, which is the byte order
    %   of all platforms that MATLAB supports.
    %
    %   See also protogen.runtime.encodeValues.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        type (1,1) string
    end

    import protogen.runtime.decodeVarints
    import protogen.runtime.decodeZigzag

    low32 = uint64(4294967295);
    switch type
        case {"int32", "enum"}
            % Negative values are sign-extended to 64 bits on the wire.
            values = reinterpret(uint32(bitand(decodeVarints(bytes), low32)), "int32");
        case "int64"
            values = reinterpret(decodeVarints(bytes), "int64");
        case "uint32"
            values = uint32(bitand(decodeVarints(bytes), low32));
        case "uint64"
            values = decodeVarints(bytes);
        case "sint32"
            values = int32(decodeZigzag(bitand(decodeVarints(bytes), low32)));
        case "sint64"
            values = decodeZigzag(decodeVarints(bytes));
        case "bool"
            values = decodeVarints(bytes) ~= 0;
        case "fixed64"
            values = fixedWidth(bytes, 8, "uint64");
        case "sfixed64"
            values = fixedWidth(bytes, 8, "int64");
        case "double"
            values = fixedWidth(bytes, 8, "double");
        case "fixed32"
            values = fixedWidth(bytes, 4, "uint32");
        case "sfixed32"
            values = fixedWidth(bytes, 4, "int32");
        case "float"
            values = fixedWidth(bytes, 4, "single");
        otherwise
            error("protobuf:runtime:unknownType", "Unknown numeric field type ""%s"".", type);
    end
end

function values = fixedWidth(bytes, nBytesPerValue, className)
    %FIXEDWIDTH  Reinterpret bytes as column of fixed-width values.

    arguments
        bytes (1,:) uint8
        nBytesPerValue (1,1) double
        className (1,1) string
    end

    if mod(numel(bytes), nBytesPerValue) ~= 0
        error("protobuf:wire:malformed", "The data does not hold whole %s values.", className);
    end
    values = reinterpret(bytes, className);
end

function values = reinterpret(source, className)
    %REINTERPRET  typecast to a column, which also handles empty input.

    arguments
        source
        className (1,1) string
    end

    if isempty(source)
        values = zeros(0, 1, className);
    else
        values = typecast(source(:), className);
    end
end
