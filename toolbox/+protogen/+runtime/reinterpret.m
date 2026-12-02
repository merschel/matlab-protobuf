function converted = reinterpret(source, className)
    %REINTERPRET  Read the bytes of an array as values of another class.
    %
    %   converted = reinterpret(source, className) returns the memory of
    %   SOURCE as column of the class CLASSNAME, like typecast, which needs a
    %   vector and fails on some empty arrays. Empty input yields a 0-by-1
    %   array of CLASSNAME.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        source
        className (1,1) string
    end

    if isempty(source)
        converted = zeros(0, 1, className);
    else
        converted = typecast(source(:), className);
    end
end
