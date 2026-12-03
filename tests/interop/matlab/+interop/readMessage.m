function [message, note] = readMessage(file, className, format)
    %READMESSAGE  Read a message from a binary or JSON file with a generated class.
    %
    %   [message, note] = interop.readMessage(file, className, format) decodes
    %   FILE with the class CLASSNAME. FORMAT is "binpb" or "json". Errors of
    %   the generated code are not caught.
    %
    %   JSON of proto2 messages may hold extensions, written as
    %   "[package.name]", which the generated code does not know. Such a text
    %   is read again with IgnoreUnknownFields, and NOTE says so; otherwise
    %   NOTE is "".

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        file (1,1) string
        className (1,1) string
        format (1,1) string {mustBeMember(format, ["binpb", "json"])}
    end

    note = "";
    if format == "binpb"
        message = feval(className + ".decode", protogen.internal.readBytes(file));
        return
    end
    text = string(native2unicode(protogen.internal.readBytes(file), "UTF-8"));
    try
        message = feval(className + ".fromJson", text);
    catch exception
        isExtension = exception.identifier == "protobuf:json:unknownField" && contains(exception.message, """[");
        if ~isExtension
            rethrow(exception);
        end
        message = feval(className + ".fromJson", text, IgnoreUnknownFields=true);
        note = "extension ignored";
    end
end
