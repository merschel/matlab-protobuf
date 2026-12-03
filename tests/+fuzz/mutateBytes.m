function bytes = mutateBytes(bytes, stream)
    %MUTATEBYTES  Change an encoded message at random places.
    %
    %   bytes = fuzz.mutateBytes(bytes, stream) applies one to three random
    %   changes to the uint8 row BYTES and returns the result: a flipped bit,
    %   another byte, a byte at a limit of the varint encoding, inserted
    %   bytes, a removed range, a cut end, a repeated range or a range copied
    %   from another place. STREAM is the RandStream that decides, so that a
    %   run can be repeated with its seed.
    %
    %   See also fuzz.mutateText, fuzz.checkInput.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        stream (1,1) RandStream
    end

    % Bytes at which the varint encoding changes its meaning.
    limits = uint8([0 1 127 128 255]);
    nMutations = randi(stream, 3);
    for idxMutation = 1:nMutations
        nBytes = numel(bytes);
        if nBytes == 0
            bytes = randomBytes(stream, randi(stream, 4));
            continue
        end
        idxAt = randi(stream, nBytes);
        idxTo = min(nBytes, idxAt + randi(stream, 8) - 1);
        switch randi(stream, 8)
            case 1
                bytes(idxAt) = bitxor(bytes(idxAt), uint8(2 ^ (randi(stream, 8) - 1)));
            case 2
                bytes(idxAt) = randomBytes(stream, 1);
            case 3
                bytes(idxAt) = limits(randi(stream, numel(limits)));
            case 4
                bytes = [bytes(1:idxAt - 1), randomBytes(stream, randi(stream, 4)), bytes(idxAt:end)];
            case 5
                bytes(idxAt:idxTo) = [];
            case 6
                bytes = bytes(1:idxAt);
            case 7
                bytes = [bytes(1:idxTo), bytes(idxAt:idxTo), bytes(idxTo + 1:end)];
            otherwise
                idxFrom = randi(stream, nBytes);
                copied = bytes(idxFrom:min(nBytes, idxFrom + randi(stream, 16)));
                bytes = [bytes(1:idxAt), copied, bytes(idxAt + 1:end)];
        end
    end
end

function bytes = randomBytes(stream, nBytes)
    %RANDOMBYTES  Row of random bytes.

    arguments
        stream (1,1) RandStream
        nBytes (1,1) double
    end

    bytes = uint8(randi(stream, 256, 1, nBytes) - 1);
end
