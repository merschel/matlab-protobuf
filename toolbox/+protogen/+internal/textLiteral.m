function literals = textLiteral(texts)
    %TEXTLITERAL  MATLAB source code of string scalars that hold given texts.
    %
    %   literals = textLiteral(texts) returns, for every element of TEXTS, an
    %   expression that yields this text as string scalar. Quotes are doubled.
    %   Control characters and the line separators of Unicode, which would end
    %   the literal or the line, are written as newline or char(code): the
    %   text a"b followed by a line feed becomes "a""b" + newline + "".
    %
    %   A schema may hold any text, e.g. as json_name of a field. Every text
    %   of a schema that the generated code holds as string must therefore
    %   pass through this function, else the schema could end the literal and
    %   add code of its own.
    %
    %   See also protogen.internal.commentText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        texts string
    end

    literals = """" + replace(texts, """", """""") + """";
    % The Code Analyzer prefers newline to char(10).
    literals = replace(literals, newline, """ + newline + """);
    literals = regexprep(literals, "[\x00-\x1F\x7F\x{85}\x{2028}\x{2029}]", ...
        """ + char(${sprintf('%d', double($0))}) + """);
end
