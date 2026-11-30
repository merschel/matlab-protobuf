function encoded = encodeZigzag(values)
    %ENCODEZIGZAG  Map signed integers to unsigned ones with small magnitudes.
    %
    %   encoded = encodeZigzag(values) applies the zigzag encoding of the
    %   protobuf types sint32 and sint64 to the int64 VALUES: 0, -1, 1, -2, ...
    %   become 0, 1, 2, 3, ... The result is uint64 with the size of VALUES.
    %
    %   See also protogen.runtime.decodeZigzag.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        values int64
    end

    if isempty(values)
        encoded = zeros(size(values), "uint64");
        return
    end
    % (n << 1) ^ (n >> 63): the shift drops the sign bit, and all bits are
    % inverted for negative numbers.
    encoded = bitshift(reshape(typecast(values(:), "uint64"), size(values)), 1);
    isNegative = values < 0;
    encoded(isNegative) = bitcmp(encoded(isNegative));
end
