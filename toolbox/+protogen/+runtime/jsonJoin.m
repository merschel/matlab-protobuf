function text = jsonJoin(opening, items, closing, isPretty, level)
    %JSONJOIN  Put the members of an object or the elements of an array together.
    %
    %   text = jsonJoin(opening, items, closing, isPretty, level) returns
    %   OPENING, the ITEMS separated by commas, and CLOSING. With ISPRETTY,
    %   every item gets its own line, indented by two spaces per LEVEL of the
    %   items; CLOSING is indented one level less.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        opening (1,1) string
        items (:,1) string
        closing (1,1) string
        isPretty (1,1) logical
        level (1,1) double
    end

    if isempty(items)
        text = opening + closing;
    elseif isPretty
        indentation = string(repmat(' ', 1, 2 * level));
        outdentation = string(repmat(' ', 1, 2 * (level - 1)));
        text = opening + newline + indentation + join(items, "," + newline + indentation) ...
            + newline + outdentation + closing;
    else
        text = opening + join(items, ",") + closing;
    end
end
