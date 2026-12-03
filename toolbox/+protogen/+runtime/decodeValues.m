function numbers = decodeValues(bytes, type)
    %DECODEVALUES  Decode the values of a numeric field that follow each other.
    %
    %   numbers = decodeValues(bytes, type) decodes BYTES, which hold any number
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
    import protogen.runtime.reinterpret

    low32 = uint64(4294967295);
    switch type
        case {"int32", "enum"}
            % Negative values are sign-extended to 64 bits on the wire.
            numbers = reinterpret(uint32(bitand(decodeVarints(bytes), low32)), "int32");
        case "int64"
            numbers = reinterpret(decodeVarints(bytes), "int64");
        case "uint32"
            numbers = uint32(bitand(decodeVarints(bytes), low32));
        case "uint64"
            numbers = decodeVarints(bytes);
        case "sint32"
            numbers = int32(decodeZigzag(bitand(decodeVarints(bytes), low32)));
        case "sint64"
            numbers = decodeZigzag(decodeVarints(bytes));
        case "bool"
            numbers = decodeVarints(bytes) ~= 0;
        case "fixed64"
            numbers = fixedWidth(bytes, 8, "uint64");
        case "sfixed64"
            numbers = fixedWidth(bytes, 8, "int64");
        case "double"
            numbers = fixedWidth(bytes, 8, "double");
        case "fixed32"
            numbers = fixedWidth(bytes, 4, "uint32");
        case "sfixed32"
            numbers = fixedWidth(bytes, 4, "int32");
        case "float"
            numbers = fixedWidth(bytes, 4, "single");
        otherwise
            error("protobuf:runtime:unknownType", "Unknown numeric field type ""%s"".", type);
    end
end

function numbers = fixedWidth(bytes, nBytesPerValue, className)
    %FIXEDWIDTH  Reinterpret bytes as column of fixed-width values.

    arguments
        bytes (1,:) uint8
        nBytesPerValue (1,1) double
        className (1,1) string
    end

    import protogen.runtime.reinterpret

    if mod(numel(bytes), nBytesPerValue) ~= 0
        error("protobuf:wire:malformed", "The data does not hold whole %s numbers.", className);
    end
    numbers = reinterpret(bytes, className);
end
