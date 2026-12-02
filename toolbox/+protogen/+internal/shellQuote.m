function quoted = shellQuote(texts, isWindows)
    %SHELLQUOTE  Quote arguments of a command line for the shell that system starts.
    %
    %   quoted = shellQuote(texts) returns every element of TEXTS so that the
    %   shell passes it on as one argument and unchanged. Names of files and
    %   folders must not reach a command line without it: in double quotes, a
    %   shell of Unix still replaces $NAME, $(command) and `command`, so a
    %   folder named $(...) would run a command.
    %
    %   On Unix, the text stands in single quotes, in which the shell replaces
    %   nothing; a single quote of the text is written as '\''. On Windows, it
    %   stands in double quotes, and backslashes at its end are doubled, else
    %   the last one would hide the closing quote from the program. A name of
    %   Windows cannot hold a double quote, so a text with one throws
    %   protogen:protoc:invalidArgument. cmd replaces %NAME% also in double
    %   quotes; nothing reliable prevents that on a command line.
    %
    %   quoted = shellQuote(texts, isWindows) quotes for Windows if ISWINDOWS is
    %   true and for Unix otherwise, whatever the system is.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        texts string
        isWindows (1,1) logical = ispc
    end

    if isWindows
        if any(contains(texts, """"), "all")
            error("protogen:protoc:invalidArgument", ...
                "An argument of a command line must not contain a double quote on Windows.");
        end
        quoted = """" + regexprep(texts, "(\\+)$", "$1$1") + """";
    else
        quoted = "'" + replace(texts, "'", "'\''") + "'";
    end
end
