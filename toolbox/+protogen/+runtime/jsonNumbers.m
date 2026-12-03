function numbers = jsonNumbers(chars, type)
    %JSONNUMBERS  Convert the text of a JSON array of numbers in one call.
    %
    %   numbers = jsonNumbers(chars, type) converts CHARS, numbers separated by
    %   commas as jsonParse returns them for an array of numbers, to a column
    %   for the field type TYPE of the proto language. Integers keep all their
    %   digits. A number that is not valid for TYPE throws
    %   protobuf:json:invalidValue.
    %
    %   See also protogen.runtime.jsonParse, protogen.runtime.jsonScalarValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        % char, because the text may be large and sscanf reads it as it is.
        chars (1,:) char
        type (1,1) string
    end

    import protogen.runtime.jsonScalarValue

    nNumbers = nnz(chars == ',') + 1;
    isFloat = type == "double" || type == "float";
    isUnsigned64 = ismember(type, ["uint64", "fixed64"]);
    if isFloat
        [numbers, ~, ~, idxNext] = sscanf(chars, "%f ,");
        % sscanf also reads a plus sign in front of a number, which JSON only
        % allows in an exponent.
        isForeign = chars == '+' & ~[false, chars(1:end-1) == 'e' | chars(1:end-1) == 'E'];
    elseif isUnsigned64
        % sscanf reads a negative number as the unsigned number with the same bits.
        [numbers, ~, ~, idxNext] = sscanf(chars, "%lu ,");
        isForeign = chars == '.' | chars == 'e' | chars == 'E' | chars == '+' | chars == '-';
    else
        % 32-bit integers and enum numbers are read with 64 bits and narrowed below.
        [numbers, ~, ~, idxNext] = sscanf(chars, "%ld ,");
        isForeign = chars == '.' | chars == 'e' | chars == 'E' | chars == '+';
    end

    % sscanf stops at text that is no plain number of the expected kind, e.g.
    % at an exponent in an integer or at a letter, and saturates integers
    % beyond 64 bits. The fast way is only taken if sscanf read the text to its
    % end and found as many numbers as the commas announce; everything else is
    % left to the careful conversion of single numbers.
    isPlain = numel(numbers) == nNumbers && all(isspace(chars(idxNext:end))) && ~any(isForeign);
    if isPlain && ~isFloat
        % The limits may be saturated values. The lower limit of an unsigned
        % type is 0, an ordinary value, and a minus sign was excluded above.
        isPlain = ~any(numbers == intmax(class(numbers)));
        if ~isUnsigned64
            isPlain = isPlain && ~any(numbers == intmin(class(numbers)));
        end
    end
    if isFloat
        % A number beyond the range of double, e.g. 1e400, is read as infinity.
        isPlain = isPlain && all(isfinite(numbers));
    end
    if type == "float"
        % A number that becomes infinite as single is no valid float. One
        % that rounds to the largest float is, although it is larger as double.
        isPlain = isPlain && ~any(isinf(single(numbers)));
        numbers = single(numbers);
    end
    if isPlain && ismember(type, ["int32", "sint32", "sfixed32", "enum", "uint32", "fixed32"])
        className = "int32";
        if type == "uint32" || type == "fixed32"
            className = "uint32";
        end
        narrow = cast(numbers, className);
        % Integer conversions saturate, so a value that changed was out of range.
        isPlain = all(int64(narrow) == numbers);
        numbers = narrow;
    end
    if isPlain
        return
    end
    tokens = strip(split(string(chars), ","));
    parts = cell(nNumbers, 1);
    for idxNumber = 1:nNumbers
        parts{idxNumber} = jsonScalarValue(char(tokens(idxNumber)), type, "");
    end
    numbers = vertcat(parts{:});
end
