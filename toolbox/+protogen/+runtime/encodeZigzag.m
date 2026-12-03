function encoded = encodeZigzag(numbers)
    %ENCODEZIGZAG  Map signed integers to unsigned ones with small magnitudes.
    %
    %   encoded = encodeZigzag(numbers) applies the zigzag encoding of the
    %   protobuf types sint32 and sint64 to the int64 NUMBERS: 0, -1, 1, -2, ...
    %   become 0, 1, 2, 3, ... The result is uint64 with the size of NUMBERS.
    %
    %   See also protogen.runtime.decodeZigzag.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        numbers int64
    end

    if isempty(numbers)
        encoded = zeros(size(numbers), "uint64");
        return
    end
    % (n << 1) ^ (n >> 63): the shift drops the sign bit, and all bits are
    % inverted for negative numbers.
    encoded = bitshift(reshape(typecast(numbers(:), "uint64"), size(numbers)), 1);
    isNegative = numbers < 0;
    encoded(isNegative) = bitcmp(encoded(isNegative));
end
