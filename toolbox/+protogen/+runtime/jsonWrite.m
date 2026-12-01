function text = jsonWrite(className, message, isPretty)
    %JSONWRITE  Write a message in the JSON format of protocol buffers.
    %
    %   text = jsonWrite(className, message, isPretty) returns the JSON text of
    %   MESSAGE, a struct of the generated message class CLASSNAME, following
    %   https://protobuf.dev/programming-guides/json/. ISPRETTY adds line
    %   breaks and an indentation of two spaces.
    %
    %   The generated toJson methods call this function.
    %
    %   See also protogen.runtime.jsonRead, protogen.runtime.jsonMessageText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        message (1,1) struct
        isPretty (1,1) logical
    end

    import protogen.runtime.jsonMessageText

    text = jsonMessageText(className, message, isPretty, 0);
end
