function numbers = decodeZigzag(encoded)
    %DECODEZIGZAG  Restore signed integers from their zigzag encoding.
    %
    %   numbers = decodeZigzag(encoded) inverts encodeZigzag: the uint64 numbers
    %   0, 1, 2, 3, ... become the int64 numbers 0, -1, 1, -2, ...
    %
    %   See also protogen.runtime.encodeZigzag.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        encoded uint64
    end

    if isempty(encoded)
        numbers = zeros(size(encoded), "int64");
        return
    end
    % (n >> 1) ^ -(n & 1): odd numbers stand for negative values.
    halves = bitshift(encoded, -1);
    isNegative = bitand(encoded, uint64(1)) == 1;
    halves(isNegative) = bitcmp(halves(isNegative));
    numbers = reshape(typecast(halves(:), "int64"), size(encoded));
end
