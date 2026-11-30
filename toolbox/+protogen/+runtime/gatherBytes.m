function gathered = gatherBytes(bytes, idxStarts, idxEnds)
    %GATHERBYTES  Concatenate several ranges of a byte array.
    %
    %   gathered = gatherBytes(bytes, idxStarts, idxEnds) returns the bytes of
    %   the one-based ranges idxStarts(k):idxEnds(k) one after the other as
    %   uint8 row. An empty range has idxEnds(k) == idxStarts(k) - 1.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        idxStarts (:,1) double
        idxEnds (:,1) double
    end

    if isempty(idxStarts)
        gathered = zeros(1, 0, "uint8");
        return
    end
    if isscalar(idxStarts)
        gathered = bytes(idxStarts:idxEnds);
        return
    end
    nPerRange = idxEnds - idxStarts + 1;
    nTotal = sum(nPerRange);
    % Index of every gathered byte: the start of its range plus its position in
    % the range, which is its running number minus the bytes of earlier ranges.
    nBefore = cumsum([0; nPerRange(1:end-1)]);
    idxBytes = repelem(idxStarts - nBefore, nPerRange, 1) + (0:nTotal - 1)';
    gathered = bytes(idxBytes');
end
