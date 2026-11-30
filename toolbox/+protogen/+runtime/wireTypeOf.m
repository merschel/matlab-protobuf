function wireType = wireTypeOf(type)
    %WIRETYPEOF  Wire type that a protobuf field type is encoded with.
    %
    %   wireType = wireTypeOf(type) returns 0 (varint), 1 (64-bit), 2
    %   (length-delimited) or 5 (32-bit) for the name of a field type of the
    %   proto language, e.g. "sint64". Enum fields have the type "enum".

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        type (1,1) string
    end

    switch type
        case {"int32", "int64", "uint32", "uint64", "sint32", "sint64", "bool", "enum"}
            wireType = 0;
        case {"fixed64", "sfixed64", "double"}
            wireType = 1;
        case {"string", "bytes", "message"}
            wireType = 2;
        case {"fixed32", "sfixed32", "float"}
            wireType = 5;
        otherwise
            error("protobuf:runtime:unknownType", "Unknown field type ""%s"".", type);
    end
end
