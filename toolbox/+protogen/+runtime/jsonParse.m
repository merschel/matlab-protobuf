function tree = jsonParse(text)
    %JSONPARSE  Parse JSON text without losing keys or digits.
    %
    %   tree = jsonParse(text) returns the JSON value in TEXT as
    %     object   struct with the fields keys (string column) and values (cell
    %              column), in the order of the text
    %     array    cell column of values. An array that only holds numbers is a
    %              struct with the field numbers, the text between its brackets.
    %              An array that only holds strings without escapes and commas
    %              is a struct with the field texts, again the text between its
    %              brackets. jsonElements turns both into a cell column.
    %     string   string scalar
    %     number   char row with the text of the number
    %     boolean  logical scalar
    %     null     []
    %
    %   Unlike jsondecode, this keeps object keys as they are ("@type", "1"),
    %   keeps all digits of numbers, so that 64-bit integers are not rounded,
    %   and distinguishes numbers from strings. Arrays of numbers and of plain
    %   strings are not split into elements, so that millions of values can be
    %   converted in one call; 64-bit integers are strings in the JSON format
    %   of protocol buffers.
    %
    %   Malformed text throws protobuf:json:malformed.
    %
    %   See also protogen.runtime.jsonNumbers, protogen.runtime.jsonRead.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        text (1,1) string
    end

    % The text is processed as char vector, because it is cut at character
    % positions and may be large.
    chars = char(text);
    % The second alternative takes a string that is never closed as one token
    % up to the end of the text. Without it, the search would start again at
    % every escaped quote of such a string and take quadratic time. Digits are
    % written as [0-9], because \d also matches the digits of other scripts.
    pattern = ['"(?:[^"\\]|\\.)*"|"(?:[^"\\]|\\.)*\\?$|', ...
        '-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?|true|false|null|[\[\]{}:,]'];
    [idxStarts, idxEnds] = regexp(chars, pattern, "start", "end");
    nTokens = numel(idxStarts);

    % Everything between the tokens must be white space.
    edges = zeros(1, numel(chars) + 1);
    edges(idxStarts) = 1;
    edges(idxEnds + 1) = edges(idxEnds + 1) - 1;
    isInToken = cumsum(edges(1:end-1)) > 0;
    % JSON knows four characters of white space; isspace knows more.
    isWhite = chars == ' ' | chars == newline | chars == char(9) | chars == char(13);
    idxBad = find(~isInToken & ~isWhite, 1);
    if ~isempty(idxBad)
        error("protobuf:json:malformed", "Unexpected character ""%s"" at position %d.", chars(idxBad), idxBad);
    end
    % Only strings can hold a control character, and there it must be escaped.
    idxControl = find(isInToken & chars < ' ', 1);
    if ~isempty(idxControl)
        error("protobuf:json:malformed", ...
            "The control character with the code %d at position %d must be escaped.", ...
            double(chars(idxControl)), idxControl);
    end
    if nTokens == 0
        error("protobuf:json:malformed", "The JSON text is empty.");
    end
    % Only the last token can be a string that is not closed.
    lastToken = chars(idxStarts(end):idxEnds(end));
    if lastToken(1) == '"' && isempty(regexp(lastToken, '^"(?:[^"\\]|\\.)*"$', "once"))
        error("protobuf:json:malformed", "The string at position %d is not closed.", idxStarts(end));
    end

    firstChars = chars(idxStarts);
    isOpen = firstChars == '[' | firstChars == '{';
    isClose = firstChars == ']' | firstChars == '}';
    isComma = firstChars == ',';
    isNumber = firstChars == '-' | (firstChars >= '0' & firstChars <= '9');
    % Nesting level of every token: brackets carry the level of their content.
    levels = cumsum(isOpen) - cumsum(isClose);
    levels(isClose) = levels(isClose) + 1;

    % On one level, opening and closing brackets alternate, so the k-th opening
    % bracket of a level belongs to the k-th closing one.
    idxOpens = find(isOpen);
    idxCloses = find(isClose);
    if numel(idxOpens) ~= numel(idxCloses) || any(cumsum(isOpen) - cumsum(isClose) < 0)
        error("protobuf:json:malformed", "The brackets of the JSON text do not match.");
    end
    [~, orderOpens] = sort(levels(idxOpens));
    [~, orderCloses] = sort(levels(idxCloses));
    idxMatching = zeros(1, nTokens);
    idxMatching(idxOpens(orderOpens)) = idxCloses(orderCloses);
    % Other implementations stop at 100 nested messages. A message in a
    % repeated field takes two brackets, so an array that is the value of a
    % member does not count. Without a limit, deeply nested arrays would
    % exhaust the stack of MATLAB in the recursive functions below; an
    % array that does not count lies directly in an object that does, so
    % the recursion stays below 200 levels.
    isMemberArray = firstChars == '[' & [false, firstChars(1:end-1) == ':'];
    idxCounted = find(isOpen & ~isMemberArray);
    steps = zeros(1, nTokens);
    steps(idxCounted) = 1;
    steps(idxMatching(idxCounted)) = -1;
    if any(cumsum(steps) > 100)
        error("protobuf:json:malformed", "The JSON text is nested deeper than 100 levels.");
    end
    % Running number of tokens that are neither a number nor a comma, to
    % recognize arrays that only hold numbers.
    nOthers = cumsum(~(isNumber | isComma));
    isText = firstChars == '"';
    nOthersThanText = cumsum(~(isText | isComma));

    % The parsing functions are nested, so that they share the token arrays
    % without copying them; MATLAB allows no arguments block in them.
    [tree, idxNext] = parseValue(1);
    if idxNext <= nTokens
        error("protobuf:json:malformed", "Unexpected text after the JSON value at position %d.", ...
            idxStarts(idxNext));
    end

        function [value, idxNext] = parseValue(idxToken)
            %PARSEVALUE  Value that starts at a token, and the token behind it.
            switch firstChars(idxToken)
                case '{'
                    [value, idxNext] = parseObject(idxToken);
                case '['
                    [value, idxNext] = parseArray(idxToken);
                case '"'
                    value = parseString(idxToken);
                    idxNext = idxToken + 1;
                case 't'
                    value = true;
                    idxNext = idxToken + 1;
                case 'f'
                    value = false;
                    idxNext = idxToken + 1;
                case 'n'
                    value = [];
                    idxNext = idxToken + 1;
                case {']', '}', ':', ','}
                    error("protobuf:json:malformed", "Unexpected ""%s"" at position %d.", ...
                        firstChars(idxToken), idxStarts(idxToken));
                otherwise
                    value = chars(idxStarts(idxToken):idxEnds(idxToken));
                    idxNext = idxToken + 1;
            end
        end

        function [value, idxNext] = parseObject(idxToken)
            %PARSEOBJECT  Object that starts at the token of its opening brace.
            idxClose = idxMatching(idxToken);
            if idxClose <= idxToken || firstChars(idxClose) ~= '}'
                error("protobuf:json:malformed", "The object at position %d is not closed.", idxStarts(idxToken));
            end
            level = levels(idxToken);
            idxInner = idxToken + 1:idxClose - 1;
            nMembers = 0;
            if ~isempty(idxInner)
                nMembers = nnz(isComma(idxInner) & levels(idxInner) == level) + 1;
            end
            memberKeys = strings(nMembers, 1);
            memberValues = cell(nMembers, 1);
            idxNext = idxToken + 1;
            for idxMember = 1:nMembers
                if idxNext + 1 >= idxClose || firstChars(idxNext) ~= '"' || firstChars(idxNext + 1) ~= ':'
                    error("protobuf:json:malformed", "A key and a colon are expected at position %d.", ...
                        idxStarts(min(idxNext, nTokens)));
                end
                memberKeys(idxMember) = parseString(idxNext);
                [memberValues{idxMember}, idxNext] = parseValue(idxNext + 2);
                idxNext = skipSeparator(idxNext, idxClose, idxMember == nMembers);
            end
            value = struct("keys", memberKeys, "values", {memberValues});
            idxNext = idxClose + 1;
        end

        function [value, idxNext] = parseArray(idxToken)
            %PARSEARRAY  Array that starts at the token of its opening bracket.
            idxClose = idxMatching(idxToken);
            if idxClose <= idxToken || firstChars(idxClose) ~= ']'
                error("protobuf:json:malformed", "The array at position %d is not closed.", idxStarts(idxToken));
            end
            idxNext = idxClose + 1;
            idxInner = idxToken + 1:idxClose - 1;
            if isempty(idxInner)
                value = cell(0, 1);
                return
            end
            if nOthers(idxClose - 1) == nOthers(idxToken)
                % Only numbers and commas: they must alternate, and the last
                % token must be a number, so their count is odd.
                if mod(numel(idxInner), 2) == 0 || any(isNumber(idxInner) ~= (mod(1:numel(idxInner), 2) == 1))
                    error("protobuf:json:malformed", "The array at position %d is malformed.", ...
                        idxStarts(idxToken));
                end
                value = struct("numbers", chars(idxStarts(idxToken) + 1:idxStarts(idxClose) - 1));
                return
            end
            if nOthersThanText(idxClose - 1) == nOthersThanText(idxToken) ...
                    && all(isText(idxInner) == (mod(1:numel(idxInner), 2) == 1))
                % Only strings. They stay one text if none of them holds a
                % comma or an escape, so that the text can be split at commas.
                span = chars(idxStarts(idxToken) + 1:idxStarts(idxClose) - 1);
                if ~any(span == '\') && nnz(span == ',') == (numel(idxInner) - 1) / 2
                    value = struct("texts", span);
                    return
                end
            end
            level = levels(idxToken);
            nElements = nnz(isComma(idxInner) & levels(idxInner) == level) + 1;
            value = cell(nElements, 1);
            idxElement = idxToken + 1;
            for idxValue = 1:nElements
                [value{idxValue}, idxElement] = parseValue(idxElement);
                idxElement = skipSeparator(idxElement, idxClose, idxValue == nElements);
            end
        end

        function idxNext = skipSeparator(idxToken, idxClose, isLast)
            %SKIPSEPARATOR  Check the token behind a member or element.
            if isLast
                if idxToken ~= idxClose
                    error("protobuf:json:malformed", "Unexpected text at position %d.", idxStarts(idxToken));
                end
                idxNext = idxToken;
            else
                if idxToken >= idxClose || ~isComma(idxToken)
                    error("protobuf:json:malformed", "A comma is expected at position %d.", ...
                        idxStarts(min(idxToken, nTokens)));
                end
                idxNext = idxToken + 1;
            end
        end

        function value = parseString(idxToken)
            %PARSESTRING  String of a token; escapes are resolved by jsondecode.
            token = chars(idxStarts(idxToken):idxEnds(idxToken));
            if any(token == '\')
                try
                    decoded = jsondecode(token);
                catch
                    error("protobuf:json:malformed", "The string at position %d holds an invalid escape.", ...
                        idxStarts(idxToken));
                end
                % jsondecode passes on half a surrogate pair of a \u escape,
                % e.g. "\uD800", which is no character: every high surrogate
                % must be followed by a low one, and every low one preceded.
                codes = double(decoded(:)');
                isHigh = codes >= 55296 & codes <= 56319;
                isLow = codes >= 56320 & codes <= 57343;
                if ~isequal([false, isHigh], [isLow, false])
                    error("protobuf:json:malformed", ...
                        "The string at position %d holds half a surrogate pair.", idxStarts(idxToken));
                end
                value = string(decoded);
            else
                value = string(token(2:end-1));
            end
        end
end
