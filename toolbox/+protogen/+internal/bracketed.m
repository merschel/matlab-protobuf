function literal = bracketed(list, nElements)
    %BRACKETED  MATLAB source code of an array, in brackets unless it has one element.
    %
    %   literal = bracketed(list, nElements) returns LIST, the code of the
    %   NELEMENTS elements with their separators, e.g. "1, 2", in square
    %   brackets. A single element stays without them, because the Code
    %   Analyzer would flag the brackets in the generated code.
    %
    %   See also protogen.internal.cellLiteral, protogen.internal.textLiteral.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        list (1,1) string
        nElements (1,1) double {mustBeInteger, mustBeNonnegative}
    end

    literal = list;
    if nElements ~= 1
        literal = "[" + list + "]";
    end
end
