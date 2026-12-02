function texts = commentText(texts)
    %COMMENTTEXT  Texts that stay on one line, for comments of generated code.
    %
    %   texts = commentText(texts) replaces the control characters and the
    %   line separators of Unicode in every element of TEXTS by visible
    %   escapes: \n, \r and \t, and \uXXXX for the others.
    %
    %   A schema may hold any text, e.g. as default value of a string field. A
    %   line break in it would end the comment that shows it, and the rest of
    %   the text would become code.
    %
    %   See also protogen.internal.textLiteral.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        texts string
    end

    texts = replace(texts, compose(["\n", "\r", "\t"]), ["\n", "\r", "\t"]);
    texts = regexprep(texts, "[\x00-\x1F\x7F\x{85}\x{2028}\x{2029}]", "\\u${dec2hex(double($0), 4)}");
end
