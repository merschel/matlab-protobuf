function bytes = encodeVarints(values)
    %ENCODEVARINTS  Encode unsigned integers as a sequence of varints.
    %
    %   bytes = encodeVarints(values) returns the varints of the uint64 VALUES
    %   one after the other as uint8 row, e.g. as payload of a packed repeated
    %   field.
    %
    %   The encoding is vectorized: there is no loop over the values.
    %
    %   See also protogen.runtime.decodeVarints.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        values (1,:) uint64
    end

    nValues = numel(values);
    if nValues == 0
        bytes = zeros(1, 0, "uint8");
        return
    end

    % A varint needs one byte per started group of seven bits.
    nBytesPerValue = ones(1, nValues);
    for nGroups = 1:9
        nBytesPerValue = nBytesPerValue + double(values >= bitshift(uint64(1), 7 * nGroups));
    end
    if all(nBytesPerValue == 1)
        bytes = uint8(values);
        return
    end

    nBytes = sum(nBytesPerValue);
    idxEnds = cumsum(nBytesPerValue);
    idxStarts = idxEnds - nBytesPerValue + 1;
    idxValue = repelem(1:nValues, nBytesPerValue);
    positions = (1:nBytes) - idxStarts(idxValue);
    bytes = uint8(bitand(bitshift(values(idxValue), -7 * positions), uint64(127)));
    % All bytes except the last one of a varint carry the continuation bit.
    isContinued = true(1, nBytes);
    isContinued(idxEnds) = false;
    bytes(isContinued) = bytes(isContinued) + 128;
end
