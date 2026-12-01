function message = jsonRead(className, text, isIgnoringUnknown)
    %JSONREAD  Read a message from the JSON format of protocol buffers.
    %
    %   message = jsonRead(className, text, isIgnoringUnknown) parses the JSON
    %   TEXT into a struct of the generated message class CLASSNAME, following
    %   https://protobuf.dev/programming-guides/json/. With ISIGNORINGUNKNOWN,
    %   names that the message does not have and unknown enum names are
    %   skipped instead of rejected.
    %
    %   The generated fromJson methods call this function.
    %
    %   See also protogen.runtime.jsonWrite, protogen.runtime.jsonMessageValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        text (1,1) string
        isIgnoringUnknown (1,1) logical
    end

    import protogen.runtime.jsonMessageValue
    import protogen.runtime.jsonParse

    message = jsonMessageValue(className, jsonParse(text), isIgnoringUnknown);
end
