function values = jsonNumbers(chars, type)
    %JSONNUMBERS  Convert the text of a JSON array of numbers in one call.
    %
    %   values = jsonNumbers(chars, type) converts CHARS, numbers separated by
    %   commas as jsonParse returns them for an array of numbers, to a column
    %   for the field type TYPE of the proto language. Integers keep all their
    %   digits. A number that is not valid for TYPE throws
    %   protobuf:json:invalidValue.
    %
    %   See also protogen.runtime.jsonParse, protogen.runtime.jsonScalar.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        chars (1,:) char
        type (1,1) string
    end

    import protogen.runtime.jsonScalar

    nNumbers = nnz(chars == ',') + 1;
    isFloat = type == "double" || type == "float";
    if isFloat
        values = sscanf(chars, "%f ,");
        if type == "float"
            values = single(values);
        end
    elseif ismember(type, ["uint64", "fixed64"])
        values = sscanf(chars, "%lu ,");
    elseif ismember(type, ["int64", "sint64", "sfixed64"])
        values = sscanf(chars, "%ld ,");
    else
        % 32-bit integers and enum numbers are read with 64 bits and narrowed below.
        values = sscanf(chars, "%ld ,");
    end

    % sscanf stops at text that is no plain number of the expected kind, e.g.
    % at an exponent in an integer, and saturates integers beyond 64 bits. Both
    % are left to the careful conversion of single numbers.
    isPlain = numel(values) == nNumbers && (isFloat || ~any(chars == '.' | chars == 'e' | chars == 'E'));
    if isPlain && ~isFloat
        isPlain = ~any(values == intmax(class(values)) | values == intmin(class(values)));
    end
    if isPlain && ismember(type, ["int32", "sint32", "sfixed32", "enum", "uint32", "fixed32"])
        className = "int32";
        if type == "uint32" || type == "fixed32"
            className = "uint32";
        end
        narrow = cast(values, className);
        % Integer conversions saturate, so a value that changed was out of range.
        isPlain = all(int64(narrow) == values);
        values = narrow;
    end
    if isPlain
        return
    end
    tokens = strip(split(string(chars), ","));
    parts = cell(nNumbers, 1);
    for idxNumber = 1:nNumbers
        parts{idxNumber} = jsonScalar(char(tokens(idxNumber)), type, "");
    end
    values = vertcat(parts{:});
end
