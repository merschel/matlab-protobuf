function value = jsonScalarValue(node, type, className)
    %JSONSCALARVALUE  Convert a parsed JSON value to the value of a scalar field.
    %
    %   value = jsonScalarValue(node, type, className) converts NODE, a value of
    %   jsonParse, for the field type TYPE of the proto language, following the
    %   JSON mapping of protocol buffers:
    %
    %     integers  number or string; 64-bit integers keep all their digits
    %     floats    number, numeric string, or "NaN", "Infinity", "-Infinity"
    %     bool      true or false
    %     string    string
    %     bytes     base64 string, standard or URL-safe, with or without padding
    %     enum      name of a value of the enum class CLASSNAME, the name that
    %               the schema sets for JSON, or number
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

    import protogen.runtime.enumJsonNames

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
                name = node;
                jsonNames = enumJsonNames(className);
                % protoc makes sure that a name for JSON is neither the
                % declared name nor the number of another value.
                enumNames = keys(jsonNames);
                idxName = find(values(jsonNames) == node, 1);
                if ~isempty(idxName)
                    name = enumNames(idxName);
                end
                try
                    value = feval(className + ".fromName", name);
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
        % The text of a JSON number is never NaN; an empty text would be. A
        % number beyond the range of double, e.g. 1e400, becomes infinite.
        if isnan(value) || isinf(value)
            invalid(node, type);
        end
    elseif isstring(node) && ismember(node, ["NaN", "Infinity", "-Infinity"])
        value = str2double(replace(node, "Infinity", "Inf"));
    elseif isstring(node)
        value = str2double(node);
        % str2double also accepts text that JSON does not, e.g. "Inf" or "1,5",
        % and returns infinity for a number beyond the range of double.
        if isnan(value) || isinf(value) || isempty(regexp(node, "^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?$", "once"))
            invalid(node, type);
        end
    else
        invalid(node, type);
    end
    if type == "float"
        % Text that rounds to the largest float, e.g. 3.4028235e38, is a bit
        % larger than realmax("single") as a double; only an overflow counts.
        if isfinite(value) && isinf(single(value))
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
    % [0-9], because \d also matches the digits of other scripts.
    if isempty(regexp(digits, "^-?[0-9]+$", "once"))
        % Other notations such as 1e3 or 5.0 are valid if they are integral.
        % They are rewritten as plain digits, so that they keep all of them.
        digits = plainDigits(digits);
        if digits == ""
            invalid(node, type);
        end
    end
    % JSON allows a minus sign in front of zero, also for an unsigned field.
    digits = regexprep(digits, "^-0+$", "0");
    % Plain integers are read with 64 bits, so that no digit is lost.
    if className == "uint64" || (className == "uint32" && ~startsWith(digits, "-"))
        wide = sscanf(digits, "%lu");
        isExact = compose("%u", wide) == regexprep(digits, "^0+(?=[0-9])", "");
    else
        wide = sscanf(digits, "%ld");
        isExact = compose("%d", wide) == regexprep(digits, "^(-?)0+(?=[0-9])", "$1");
    end
    if ~isscalar(wide) || ~isExact
        invalid(node, type);
    end
    value = cast(wide, className);
    % Integer conversions saturate, so a value that changed was out of range.
    if double(value) ~= double(wide) || (isinteger(wide) && cast(value, class(wide)) ~= wide)
        invalid(node, type);
    end
end

function digits = plainDigits(text)
    %PLAINDIGITS  Integer in decimal or exponent notation as plain digits; "" if it is none.
    %   "1.5e3" becomes "1500" and "-20.0" becomes "-20". A number with a
    %   fraction, like "1.5" or "1e-1", yields "".

    arguments
        text (1,1) string
    end

    digits = "";
    % Fraction and exponent match the empty text if they are missing, because
    % regexp leaves out the token of a group that takes no part in the match.
    tokens = regexp(text, "^(-?)([0-9]+)(\.[0-9]+|)([eE][+-]?[0-9]+|)$", "tokens", "once");
    if isempty(tokens)
        return
    end
    fraction = erase(tokens(3), ".");
    mantissa = tokens(2) + fraction;
    nShift = -strlength(fraction);
    if strlength(tokens(4)) > 0
        nShift = nShift + double(extractAfter(tokens(4), 1));
    end
    isZero = ~contains(mantissa, regexpPattern("[1-9]"));
    if isZero
        mantissa = "0";
    elseif nShift > 20
        % More digits than the largest 64-bit integer has; no need to write them out.
        return
    elseif nShift >= 0
        mantissa = mantissa + string(repmat('0', 1, nShift));
    else
        % The digits behind the decimal point must all be zero.
        nKept = strlength(mantissa) + nShift;
        if nKept < 1 || contains(extractAfter(mantissa, nKept), regexpPattern("[1-9]"))
            return
        end
        mantissa = extractBefore(mantissa, nKept + 1);
    end
    digits = tokens(1) + mantissa;
end

function bytes = decodeBase64(text)
    %DECODEBASE64  Bytes of standard or URL-safe base64 text, padded or not.

    arguments
        text (1,1) string
    end

    text = replace(replace(text, "-", "+"), "_", "/");
    % Padding only stands at the end; a = elsewhere is rejected below.
    text = regexprep(text, "=+$", "");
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
    elseif iscell(node) || (isstruct(node) && ~isfield(node, "keys"))
        % Arrays of numbers or plain strings arrive as a struct with one text.
        shown = "an array";
    elseif isstruct(node)
        shown = "an object";
    else
        shown = "null";
    end
    throwAsCaller(MException("protobuf:json:invalidValue", ...
        "%s is not a valid JSON value for a field of the type %s.", shown, type));
end
