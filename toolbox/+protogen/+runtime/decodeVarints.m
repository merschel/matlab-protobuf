function numbers = decodeVarints(bytes)
    %DECODEVARINTS  Decode a sequence of varints.
    %
    %   numbers = decodeVarints(bytes) decodes the varints that are stored one
    %   after the other in BYTES, e.g. the payload of a packed repeated field,
    %   and returns them as uint64 column. Bits beyond 64 are dropped, as the
    %   protobuf encoding specifies.
    %
    %   The decoding is vectorized: there is no loop over the bytes.
    %
    %   See also protogen.runtime.encodeVarints.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
    end

    nBytes = numel(bytes);
    if nBytes == 0
        numbers = zeros(0, 1, "uint64");
        return
    end
    isLast = bytes < 128;
    if ~isLast(end)
        error("protobuf:wire:malformed", "The data ends within a varint.");
    end
    if all(isLast)
        numbers = uint64(bytes(:));
        return
    end

    idxEnds = find(isLast);
    nValues = numel(idxEnds);
    idxStarts = [1, idxEnds(1:end-1) + 1];
    if any(idxEnds - idxStarts >= 10)
        error("protobuf:wire:malformed", "A varint is longer than 10 bytes.");
    end
    % Number of the varint that each byte belongs to, and the zero-based
    % position of the byte within its varint.
    idxValue = cumsum([1, isLast(1:end-1)]);
    positions = (1:nBytes) - idxStarts(idxValue);
    payloads = double(bitand(bytes, 127));

    % The first seven bytes carry 49 bits, which a double sums up exactly. The
    % remaining bytes are summed up separately and shifted into place.
    isLow = positions < 7;
    low = accumarray(idxValue(isLow)', payloads(isLow)' .* 2 .^ (7 * positions(isLow)'), [nValues, 1]);
    numbers = uint64(low);
    if ~all(isLow)
        isHigh = ~isLow;
        high = accumarray(idxValue(isHigh)', ...
            payloads(isHigh)' .* 2 .^ (7 * (positions(isHigh)' - 7)), [nValues, 1]);
        numbers = bitor(numbers, bitshift(uint64(high), 49));
    end
end
