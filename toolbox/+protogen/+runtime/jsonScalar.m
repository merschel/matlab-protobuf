function value = jsonScalar(node, type, className)
    %JSONSCALAR  Convert a parsed JSON value to the value of a scalar field.
    %
    %   value = jsonScalar(node, type, className) converts NODE, a value of
    %   jsonParse, for the field type TYPE of the proto language, following the
    %   JSON mapping of protocol buffers:
    %
    %     integers  number or string; 64-bit integers keep all their digits
    %     floats    number, numeric string, or "NaN", "Infinity", "-Infinity"
    %     bool      true or false
    %     string    string
    %     bytes     base64 string, standard or URL-safe, with or without padding
    %     enum      name of a value of the enum class CLASSNAME, or number
    %
    %   A value that is not valid for TYPE throws protobuf:json:invalidValue.
    %
    %   See also protogen.runtime.jsonParse, protogen.runtime.jsonNumbers.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        node
        type (1,1) string
        className (1,1) string
    end

    switch type
        case "string"
            if ~isstring(node)
                invalid(node, type);
            end
            value = node;
        case "bool"
            if ~islogical(node)
                invalid(node, type);
            end
            value = node;
        case "bytes"
            if ~isstring(node)
                invalid(node, type);
            end
            value = decodeBase64(node);
        case "enum"
            if isstring(node)
                try
                    value = feval(className + ".fromName", node);
                catch
                    invalid(node, type);
                end
            else
                value = integerOf(node, "int32", type);
            end
        case {"double", "float"}
            value = floatOf(node, type);
        case {"int32", "sint32", "sfixed32"}
            value = integerOf(node, "int32", type);
        case {"uint32", "fixed32"}
            value = integerOf(node, "uint32", type);
        case {"int64", "sint64", "sfixed64"}
            value = integerOf(node, "int64", type);
        case {"uint64", "fixed64"}
            value = integerOf(node, "uint64", type);
        otherwise
            error("protobuf:runtime:unknownType", "Unknown scalar field type ""%s"".", type);
    end
end

function value = floatOf(node, type)
    %FLOATOF  Floating-point value of a JSON number or string.

    arguments
        node
        type (1,1) string
    end

    if ischar(node)
        value = str2double(node);
        % The text of a JSON number is never NaN; an empty text would be.
        if isnan(value)
            invalid(node, type);
        end
    elseif isstring(node) && ismember(node, ["NaN", "Infinity", "-Infinity"])
        value = str2double(replace(node, "Infinity", "Inf"));
    elseif isstring(node)
        value = str2double(node);
        % str2double also accepts text that JSON does not, e.g. "Inf" or "1,5".
        if isnan(value) || isempty(regexp(node, "^-?\d+(\.\d+)?([eE][+-]?\d+)?$", "once"))
            invalid(node, type);
        end
    else
        invalid(node, type);
    end
    if type == "float"
        if isfinite(value) && abs(value) > realmax("single")
            invalid(node, type);
        end
        value = single(value);
    end
end

function value = integerOf(node, className, type)
    %INTEGEROF  Integer value of a JSON number or string, without rounding.

    arguments
        node
        className (1,1) string
        type (1,1) string
    end

    if ~(ischar(node) || isstring(node))
        invalid(node, type);
    end
    digits = string(node);
    if ~isempty(regexp(digits, "^-?\d+$", "once"))
        % Plain integers are read with 64 bits, so that no digit is lost.
        if className == "uint64" || (className == "uint32" && ~startsWith(digits, "-"))
            wide = sscanf(digits, "%lu");
            isExact = compose("%u", wide) == regexprep(digits, "^0+(?=\d)", "");
        else
            wide = sscanf(digits, "%ld");
            isExact = compose("%d", wide) == regexprep(digits, "^(-?)0+(?=\d)", "$1") ...
                || (wide == 0 && digits == "-0");
        end
        if ~isscalar(wide) || ~isExact
            invalid(node, type);
        end
    else
        % Other notations such as 1e3 or 5.0 are valid if they are integral.
        wide = str2double(digits);
        if isnan(wide) || wide ~= fix(wide) || abs(wide) >= 2^53 ...
                || isempty(regexp(digits, "^-?\d+(\.\d+)?([eE][+-]?\d+)?$", "once"))
            invalid(node, type);
        end
    end
    value = cast(wide, className);
    % Integer conversions saturate, so a value that changed was out of range.
    if double(value) ~= double(wide) || (isinteger(wide) && cast(value, class(wide)) ~= wide)
        invalid(node, type);
    end
end

function bytes = decodeBase64(text)
    %DECODEBASE64  Bytes of standard or URL-safe base64 text, padded or not.

    arguments
        text (1,1) string
    end

    text = replace(replace(text, "-", "+"), "_", "/");
    text = erase(text, "=");
    if ~isempty(regexp(text, "[^A-Za-z0-9+/]", "once")) || mod(strlength(text), 4) == 1
        invalid(text, "bytes");
    end
    text = text + string(repmat('=', 1, mod(-strlength(text), 4)));
    if strlength(text) == 0
        bytes = zeros(1, 0, "uint8");
    else
        bytes = reshape(matlab.net.base64decode(char(text)), 1, []);
    end
end

function invalid(node, type)
    %INVALID  Throw the error for a JSON value that does not fit its field.

    arguments
        node
        type (1,1) string
    end

    if ischar(node) || isstring(node)
        shown = string(node);
    elseif islogical(node)
        shown = string(node);
    elseif isempty(node)
        shown = "null";
    elseif iscell(node)
        shown = "an array";
    else
        shown = "an object";
    end
    throwAsCaller(MException("protobuf:json:invalidValue", ...
        "%s is not a valid JSON value for a field of the type %s.", shown, type));
end
