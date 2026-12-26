function checkSingular(value, type)
    %CHECKSINGULAR  Reject a value that is not one value of a singular field.
    %
    %   checkSingular(value, type) throws protobuf:message:invalidValue if
    %   VALUE cannot be the value of a singular field of the type TYPE of the
    %   proto language: a number, a logical value or an enum number must be
    %   scalar, text must be one string or one row of characters and not
    %   missing. Any array of bytes is one value of a bytes field.
    %
    %   Without the check, an array in a singular field would be written as
    %   one tag with several values, which no reader can decode.
    %
    %   See also protogen.runtime.writeScalar, protogen.runtime.jsonMembers.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        value
        type (1,1) string
    end

    import protogen.runtime.rejectMissing

    if type == "bytes"
        return
    end
    if type == "string"
        isOneValue = (isstring(value) && isscalar(value)) || (ischar(value) && (isrow(value) || isempty(value)));
    else
        isOneValue = isscalar(value);
    end
    if ~isOneValue
        error("protobuf:message:invalidValue", ...
            "A singular field of the type %s must hold one value, not an array of the size %s.", ...
            type, join(string(size(value)), "x"));
    end
    if isstring(value)
        rejectMissing(value);
    end
end
