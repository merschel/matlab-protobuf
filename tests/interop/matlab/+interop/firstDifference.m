function text = firstDifference(expected, actual, path)
    %FIRSTDIFFERENCE  Where two canonical messages first differ, as text.
    %
    %   text = interop.firstDifference(expected, actual) returns the path of
    %   the first difference with both values, e.g.
    %   "f_nested.id: 1 vs 0", or "" if the two are equal. EXPECTED and ACTUAL
    %   are results of interop.canonical.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        expected
        actual
        path (1,1) string = "message"
    end

    import interop.firstDifference

    text = "";
    if isequal(expected, actual)
        return
    end
    if ~strcmp(class(expected), class(actual))
        text = path + ": " + shortText(expected) + " vs " + shortText(actual);
        return
    end
    if isstruct(expected)
        expectedNames = string(fieldnames(expected));
        actualNames = string(fieldnames(actual));
        if ~isequal(sort(expectedNames), sort(actualNames))
            text = path + ": fields " + join(setxor(expectedNames, actualNames), ", ") + " differ";
            return
        end
        if numel(expected) ~= numel(actual)
            text = path + ": " + numel(expected) + " vs " + numel(actual) + " elements";
            return
        end
        for idxElement = 1:numel(expected)
            elementPath = path;
            if numel(expected) > 1
                elementPath = path + "(" + idxElement + ")";
            end
            for name = expectedNames'
                text = firstDifference(expected(idxElement).(name), actual(idxElement).(name), elementPath + "." + name);
                if text ~= ""
                    return
                end
            end
        end
    elseif iscell(expected) && numel(expected) == numel(actual)
        for idxElement = 1:numel(expected)
            text = firstDifference(expected{idxElement}, actual{idxElement}, path + "{" + idxElement + "}");
            if text ~= ""
                return
            end
        end
    end
    if text == ""
        text = path + ": " + shortText(expected) + " vs " + shortText(actual);
    end
end

function text = shortText(value)
    %SHORTTEXT  Value as text of at most 120 characters.

    arguments
        value
    end

    if isstring(value) || ischar(value)
        text = join(string(value), " | ");
    elseif isnumeric(value) || islogical(value)
        text = string(mat2str(value));
    else
        text = "<" + class(value) + ">";
    end
    if isempty(text)
        text = "<none>";
    end
    text = replace(text, [string(newline), string(char(9))], ["\n", "\t"]);
    if strlength(text) > 120
        text = extractBefore(text, 118) + "..";
    end
end
