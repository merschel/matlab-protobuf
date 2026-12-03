function bytes = writeUnpacked(tag, numbers, type)
    %WRITEUNPACKED  Encode a repeated numeric field without packing.
    %
    %   bytes = writeUnpacked(tag, numbers, type) returns the encoded TAG
    %   followed by one value, for every element of NUMBERS, as uint8 row. This
    %   form is the default of proto2 files and that of fields with
    %   [packed = false] or the feature repeated_field_encoding = EXPANDED;
    %   the generated code also uses it for the unnamed numbers of a closed
    %   enum, which it keeps as unknown fields.
    %
    %   See also protogen.runtime.writePacked.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        numbers {mustBeNumericOrLogical}
        type (1,1) string
    end

    import protogen.runtime.encodeValues
    import protogen.runtime.wireTypeOf

    nValues = numel(numbers);
    nTagBytes = numel(tag);
    % All values are encoded in one call; the tags are then placed between them.
    encoded = encodeValues(numbers, type);
    if nValues == 0
        bytes = zeros(1, 0, "uint8");
    elseif wireTypeOf(type) == 0
        % A varint ends with the byte that is below 128, so these bytes tell
        % which value every byte belongs to.
        isLast = encoded < 128;
        isFirst = [true, isLast(1:end-1)];
        idxValueOfByte = cumsum(isFirst);
        bytes = zeros(1, numel(encoded) + nValues * nTagBytes, "uint8");
        bytes((1:numel(encoded)) + nTagBytes * idxValueOfByte) = encoded;
        % Every value is preceded by its tag and by the tags of the values before it.
        idxTagStarts = find(isFirst) + nTagBytes * (0:nValues - 1);
        for idxTagByte = 1:nTagBytes
            bytes(idxTagStarts + idxTagByte - 1) = tag(idxTagByte);
        end
    else
        % Values of fixed width: one column per value below a column of tags.
        encoded = reshape(encoded, [], nValues);
        bytes = reshape([repmat(tag(:), 1, nValues); encoded], 1, []);
    end
end
