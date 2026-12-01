function bytes = writeGroup(startTag, endTag, payload)
    %WRITEGROUP  Encode a message field in the delimited (group) encoding.
    %
    %   bytes = writeGroup(startTag, endTag, payload) returns the encoded
    %   message PAYLOAD between its start tag (wire type 3) and its end tag
    %   (wire type 4), as uint8 row. proto2 groups and fields with the feature
    %   message_encoding = DELIMITED are written this way.
    %
    %   See also protogen.runtime.writeDelimited.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        startTag (1,:) uint8
        endTag (1,:) uint8
        payload (1,:) uint8
    end

    bytes = [startTag, payload, endTag];
end
