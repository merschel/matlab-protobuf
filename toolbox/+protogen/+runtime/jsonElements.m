function elements = jsonElements(node)
    %JSONELEMENTS  Elements of a parsed JSON array as cell column.
    %
    %   elements = jsonElements(node) returns the elements of an array of
    %   jsonParse. Arrays that jsonParse kept as one text are split: numbers
    %   become char rows and strings become string scalars, like the elements
    %   of any other array. A NODE that is no array is returned unchanged.
    %
    %   See also protogen.runtime.jsonParse.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        node
    end

    elements = node;
    if ~isstruct(node)
        return
    end
    if isfield(node, "numbers")
        elements = cellstr(strip(split(string(node.numbers), ",")));
    elseif isfield(node, "texts")
        texts = strip(split(string(node.texts), ","));
        % Remove the quotation marks; the strings hold no escapes.
        texts = extractBetween(texts, 2, strlength(texts) - 1);
        elements = num2cell(texts);
    end
end
