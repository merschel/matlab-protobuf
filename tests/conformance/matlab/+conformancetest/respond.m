function respond(requestFile, responseFile, runtimeNamespace)
    %RESPOND  Answer the recorded requests of the conformance test runner.
    %
    %   conformancetest.respond(requestFile, responseFile) reads the
    %   ConformanceRequest messages that testee.py recorded in REQUESTFILE and
    %   writes one ConformanceResponse for each into RESPONSEFILE, in the same
    %   order. Both files hold their messages one after the other, each
    %   preceded by its length as four bytes in little-endian order.
    %
    %   A request holds a message as binary encoding or as JSON, the name of
    %   its type and the format in which the message is to be returned. The
    %   response holds the message in that format, or says why not:
    %
    %     parse_error      the input was rejected with an error of the runtime
    %     serialize_error  the message was read, but cannot be written
    %     runtime_error    any other error, which is a bug
    %     skipped          the text format or JSPB is asked for, or a type
    %                      that was not generated
    %
    %   conformancetest.respond(___, runtimeNamespace) names the namespace of
    %   the runtime functions of the generated classes (default
    %   "protobuf_test_messages.runtime").
    %
    %   See also conformancetest.readMessages.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        requestFile (1,1) string
        responseFile (1,1) string
        runtimeNamespace (1,1) string = "protobuf_test_messages.runtime"
    end

    import conformancetest.readMessages
    import protogen.internal.writeBytes

    registry = feval(runtimeNamespace + ".typeRegistry");
    requests = readMessages(requestFile);
    nRequests = numel(requests);
    parts = cell(1, nRequests);
    for idxRequest = 1:nRequests
        response = feval(registry("conformance.ConformanceResponse") + ".new");
        try
            request = feval(registry("conformance.ConformanceRequest") + ".decode", requests{idxRequest});
            response = answer(response, request, registry);
        catch exception
            response.runtime_error = describe(exception);
        end
        encoded = feval(registry("conformance.ConformanceResponse") + ".encode", response);
        % The length as four bytes, lowest first, whatever the byte order of the machine is.
        nBytes = numel(encoded);
        header = uint8(mod(floor(nBytes ./ [1 256 65536 16777216]), 256));
        parts{idxRequest} = [header, encoded];
    end
    writeBytes(responseFile, [parts{:}]);
end

function response = answer(response, request, registry)
    %ANSWER  Fill the response to one request.

    arguments
        response (1,1) struct
        request (1,1) struct
        registry (1,1) dictionary
    end

    % Numbers of conformance.WireFormat and conformance.TestCategory.
    formatProtobuf = 1;
    formatJson = 2;
    categoryIgnoreUnknown = 3;

    % An unset member of a oneof is [], a set one has the class of its type.
    isBinary = isa(request.protobuf_payload, "uint8");
    isJson = isstring(request.json_payload);
    if ~(isBinary || isJson) || ~ismember(request.requested_output_format, [formatProtobuf, formatJson])
        response.skipped = "MATLAB reads and writes the binary encoding and JSON only.";
        return
    end
    if ~isKey(registry, request.message_type)
        response.skipped = "No MATLAB class was generated for " + request.message_type + ".";
        return
    end
    className = registry(request.message_type);

    try
        if isBinary
            message = feval(className + ".decode", request.protobuf_payload);
        else
            message = feval(className + ".fromJson", request.json_payload, ...
                IgnoreUnknownFields=request.test_category == categoryIgnoreUnknown);
        end
    catch exception
        if isUnexpected(exception)
            rethrow(exception);
        end
        response.parse_error = describe(exception);
        return
    end

    try
        if request.requested_output_format == formatProtobuf
            response.protobuf_payload = feval(className + ".encode", message);
        else
            response.json_payload = feval(className + ".toJson", message);
        end
    catch exception
        if isUnexpected(exception)
            rethrow(exception);
        end
        response.serialize_error = describe(exception);
    end
end

function isUnexpectedError = isUnexpected(exception)
    %ISUNEXPECTED  True for an error that is not the answer of the runtime to its input.
    %   The runtime rejects input with the identifiers protobuf:wire,
    %   protobuf:json, protobuf:message and protobuf:enum. Any other error,
    %   also protobuf:runtime:unknownType, is a bug.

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
