function unknown = collectUnknown(bytes, idxTags, isUnknown)
    %COLLECTUNKNOWN  Copy the fields of a message that its schema does not know.
    %
    %   unknown = collectUnknown(bytes, idxTags, isUnknown) returns the complete
    %   encoding (tag and value) of the fields that ISUNKNOWN marks, one after
    %   the other as uint8 row. IDXTAGS are the tag positions of all fields of
    %   the message BYTES, see splitFields.
    %
    %   The generated decode methods store the result in the field
    %   unknownFields, and the encode methods write it back. A message that
    %   passes through an older version of a schema therefore keeps the fields
    %   of a newer version.
    %
    %   See also protogen.runtime.splitFields.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        idxTags (:,1) double
        isUnknown (:,1) logical
    end

    import protogen.runtime.gatherBytes

    if ~any(isUnknown)
        unknown = zeros(1, 0, "uint8");
        return
    end
    % A field ends where the tag of the next field starts.
    idxNextTags = [idxTags(2:end); numel(bytes) + 1];
    unknown = gatherBytes(bytes, idxTags(isUnknown), idxNextTags(isUnknown) - 1);
end
