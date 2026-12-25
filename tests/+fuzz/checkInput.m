function problem = checkInput(className, encoded, isIgnoringUnknown)
    %CHECKINPUT  Check what a generated class makes of an input that may be invalid.
    %
    %   problem = fuzz.checkInput(className, encoded) passes ENCODED to the
    %   class CLASSNAME, to decode if it is a uint8 row and to fromJson if it
    %   is a text, and returns "" if the class behaves as documented, else a
    %   text that says what is wrong:
    %
    %   - The input is read, or rejected with an error of the runtime
    %     (protobuf:wire, protobuf:json, protobuf:message, protobuf:enum).
    %     Any other error is a bug.
    %   - A message that was read can be encoded, and what encode wrote is
    %     read and written to the same bytes again.
    %   - What toJson writes of the message is read by fromJson and written
    %     to the same text again. toJson may reject a message that came from
    %     bytes, e.g. a Timestamp beyond the year 9999, but not one that
    %     fromJson accepted.
    %
    %   fuzz.checkInput(className, encoded, isIgnoringUnknown) lets fromJson
    %   skip unknown names (default false).
    %
    %   See also fuzz.mutateBytes, fuzz.mutateText, fuzz.checkRoundTrip.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        encoded
        isIgnoringUnknown (1,1) logical = false
    end

    problem = "";
    isBinary = isa(encoded, "uint8");
    try
        if isBinary
            message = feval(className + ".decode", encoded);
        else
            message = feval(className + ".fromJson", string(encoded), IgnoreUnknownFields=isIgnoringUnknown);
        end
    catch exception
        if isUnexpected(exception)
            problem = "The input is not rejected with an error of the runtime: " + describe(exception);
        end
        return
    end

    try
        written = feval(className + ".encode", message);
        again = feval(className + ".encode", feval(className + ".decode", written));
        if ~isequal(again, written)
            problem = "The encoding of the message changes when it is read and written again.";
            return
        end
    catch exception
        % JSON may leave out a required field, which only encode checks.
        if isBinary || string(exception.identifier) ~= "protobuf:message:missingRequired"
            problem = "The message that was read cannot be encoded and decoded: " + describe(exception);
            return
        end
    end

    try
        text = feval(className + ".toJson", message);
    catch exception
        if isUnexpected(exception) || ~isBinary
            problem = "The message that was read cannot be written as JSON: " + describe(exception);
        end
        return
    end
    try
        again = feval(className + ".toJson", feval(className + ".fromJson", text));
    catch exception
        problem = "The JSON that toJson wrote is not read: " + describe(exception);
        return
    end
    if again ~= text
        problem = "The JSON of the message changes when it is read and written again.";
    end
end

function isUnexpectedError = isUnexpected(exception)
    %ISUNEXPECTED  True for an error that is not the answer of the runtime to its input.

    arguments
        exception (1,1) MException
    end

    isUnexpectedError = ~startsWith(exception.identifier, "protobuf:") ...
        || startsWith(exception.identifier, "protobuf:runtime:");
end

function text = describe(exception)
    %DESCRIBE  Identifier, text and place of an error in one line.

    arguments
        exception (1,1) MException
    end

    text = string(exception.identifier) + ": " + join(splitlines(string(exception.message)), " ");
    if ~isempty(exception.stack)
        text = text + " (" + exception.stack(1).name + ", line " + exception.stack(1).line + ")";
    end
end
