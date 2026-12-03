function messages = readMessages(filename)
    %READMESSAGES  Read the messages of a file that precedes each with its length.
    %
    %   messages = conformancetest.readMessages(filename) returns the messages
    %   of FILENAME as cell column of uint8 rows. The file holds them one
    %   after the other, each preceded by its length as four bytes in
    %   little-endian order, as the conformance test runner sends them.
    %
    %   See also conformancetest.respond.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        filename (1,1) string
    end

    import protogen.internal.readBytes

    bytes = readBytes(filename);
    nBytes = numel(bytes);
    % Every message takes at least the four bytes of its length.
    idxStarts = zeros(floor(nBytes / 4), 1);
    idxEnds = zeros(floor(nBytes / 4), 1);
    nMessages = 0;
    idxByte = 1;
    while idxByte <= nBytes
        if idxByte + 3 > nBytes
            error("conformancetest:readMessages:truncated", "%s ends within the length of a message.", filename);
        end
        nMessage = sum(double(bytes(idxByte:idxByte + 3)) .* [1 256 65536 16777216]);
        nMessages = nMessages + 1;
        idxStarts(nMessages) = idxByte + 4;
        idxEnds(nMessages) = idxByte + 3 + nMessage;
        idxByte = idxByte + 4 + nMessage;
    end
    if idxByte ~= nBytes + 1
        error("conformancetest:readMessages:truncated", "%s ends within a message.", filename);
    end
    messages = cell(nMessages, 1);
    for idxMessage = 1:nMessages
        messages{idxMessage} = bytes(idxStarts(idxMessage):idxEnds(idxMessage));
    end
end
