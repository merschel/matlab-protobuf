function problem = checkRoundTrip(className, message)
    %CHECKROUNDTRIP  Check that a valid message survives the binary encoding and JSON.
    %
    %   problem = fuzz.checkRoundTrip(className, message) encodes MESSAGE with
    %   the class CLASSNAME and returns "" if
    %
    %   - decoding and encoding again yields the same bytes, and
    %   - the message that fromJson reads from the text of toJson encodes to
    %     these bytes as well.
    %
    %   Otherwise it returns a text that says what is wrong. It returns
    %   "invalid" for a message that lacks a required field, which is no
    %   message to test with.
    %
    %   See also fuzz.randomMessage, fuzz.checkInput.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        message (1,1) struct
    end

    problem = "";
    try
        written = feval(className + ".encode", message);
    catch exception
        problem = "The message cannot be encoded: " + exception.identifier + ": " + exception.message;
        if string(exception.identifier) == "protobuf:message:missingRequired"
            problem = "invalid";
        end
        return
    end
    try
        again = feval(className + ".encode", feval(className + ".decode", written));
        fromText = feval(className + ".encode", feval(className + ".fromJson", feval(className + ".toJson", message)));
    catch exception
        problem = "The message cannot be read back: " + exception.identifier + ": " + exception.message;
        return
    end
    if ~isequal(again, written)
        problem = "The encoding changes when it is read and written again.";
    elseif ~isequal(fromText, written)
        problem = "The message changes on its way through JSON.";
    end
end
