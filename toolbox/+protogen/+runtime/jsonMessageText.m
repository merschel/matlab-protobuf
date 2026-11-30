function text = jsonMessageText(className, message, isPretty, level)
    %JSONMESSAGETEXT  JSON text of a message at a nesting level.
    %
    %   text = jsonMessageText(className, message, isPretty, level) returns the
    %   JSON text of MESSAGE, a struct of the generated class CLASSNAME. LEVEL
    %   is the nesting level of the message for the indentation, 0 for the
    %   outermost one.
    %
    %   The well-known types of google.protobuf that have a JSON form of their
    %   own, e.g. Timestamp, are written in that form.
    %
    %   See also protogen.runtime.jsonMembers, protogen.runtime.jsonWellKnownText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        message (1,1) struct
        isPretty (1,1) logical
        level (1,1) double
    end

    import protogen.runtime.jsonJoin
    import protogen.runtime.jsonMembers
    import protogen.runtime.jsonWellKnownText
    import protogen.runtime.mergeDefaults

    info = feval(className + ".schema");
    % Fields that the message does not have count as not set, like in encode.
    message = mergeDefaults(message, feval(className + ".new"));
    if startsWith(info.fullName, "google.protobuf.")
        [isSpecial, text] = jsonWellKnownText(info, message, isPretty, level);
        if isSpecial
            return
        end
    end
    text = jsonJoin("{", jsonMembers(info, message, isPretty, level), "}", isPretty, level + 1);
end
