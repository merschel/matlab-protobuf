function text = mutateText(text, stream)
    %MUTATETEXT  Change a JSON text at random places.
    %
    %   text = fuzz.mutateText(text, stream) applies one to three random
    %   changes to the JSON text TEXT and returns the result. About half of
    %   the changes keep the structure and replace a value, by a value at a
    %   limit of its type, by a value of another kind or by the value of
    %   another member; the others replace, insert, remove or repeat
    %   characters or cut the end. STREAM is the RandStream that decides.
    %
    %   See also fuzz.mutateBytes, fuzz.checkInput.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        % char, because the text is cut and joined at positions.
        text (1,:) char
        stream (1,1) RandStream
    end

    % Characters that mean something in JSON, in numbers or in timestamps.
    alphabet = '{}[]",:\ 0123456789eE+-.tfnu/_ZT';
    % Values at the limits of the field types and of other kinds.
    replacements = ["1e400", "-0", "NaN", "9223372036854775808", "-9223372036854775809", "1.5", "1e2", "0.0", ...
        "18446744073709551616", "-1", "4294967296", "1E-400", "00", "null", "true", "{}", "[]", ...
        """Infinity""", """NaN""", """-1""", """1e3""", """ 1""", """\u0000""", """\uD800"""];
    valuePattern = '(?<=:\s*)("[^"]*"|-?\d[\d.eE+-]*|true|false|null)';
    % Half of the kinds change a value and keep the structure.
    kinds = [1 2 3 4 5 5 5 6 6 6 7];
    nMutations = randi(stream, 3);
    for idxMutation = 1:nMutations
        nChars = numel(text);
        if nChars == 0
            text = '{}';
            continue
        end
        idxAt = randi(stream, nChars);
        idxTo = min(nChars, idxAt + randi(stream, 12) - 1);
        [idxStarts, idxEnds] = regexp(text, valuePattern);
        nValues = numel(idxStarts);
        switch kinds(randi(stream, numel(kinds)))
            case 1
                text(idxAt) = alphabet(randi(stream, numel(alphabet)));
            case 2
                text = [text(1:idxAt - 1), alphabet(randi(stream, numel(alphabet))), text(idxAt:end)];
            case 3
                text(idxAt:idxTo) = [];
            case 4
                text = [text(1:idxTo), text(idxAt:idxTo), text(idxTo + 1:end)];
            case 5
                if nValues > 0
                    idxValue = randi(stream, nValues);
                    replacement = char(replacements(randi(stream, numel(replacements))));
                    text = [text(1:idxStarts(idxValue) - 1), replacement, text(idxEnds(idxValue) + 1:end)];
                end
            case 6
                if nValues > 1
                    idxPair = sort(randperm(stream, nValues, 2));
                    first = text(idxStarts(idxPair(1)):idxEnds(idxPair(1)));
                    second = text(idxStarts(idxPair(2)):idxEnds(idxPair(2)));
                    text = [text(1:idxStarts(idxPair(1)) - 1), second, ...
                        text(idxEnds(idxPair(1)) + 1:idxStarts(idxPair(2)) - 1), first, text(idxEnds(idxPair(2)) + 1:end)];
                end
            otherwise
                text = text(1:idxAt);
        end
    end
end
