function literal = cellLiteral(expressions)
    %CELLLITERAL  MATLAB source code of a cell column that holds given expressions.
    %
    %   literal = cellLiteral(expressions) returns the code of a cell column
    %   with one cell per element of EXPRESSIONS, e.g. {1; "a"} for ["1";
    %   """a"""], and cell(0, 1) if there is none. The emitters use it for the
    %   columns of the struct arrays that generated code builds.
    %
    %   See also protogen.internal.textLiteral.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        expressions (:,1) string
    end

    if isempty(expressions)
        literal = "cell(0, 1)";
    else
        literal = "{" + join(expressions, "; ") + "}";
    end
end
