function names = enumJsonNames(className)
    %ENUMJSONNAMES  Names that JSON uses instead of the names of an enum.
    %
    %   names = enumJsonNames(className) returns the dictionary of the method
    %   jsonNames of the enum class CLASSNAME: its keys are names of the enum,
    %   its values the names that the schema sets for JSON. It is empty for an
    %   enum whose values have the same names in JSON.
    %
    %   Classes that were generated before version 1.1 do not have the method.
    %   They may share the runtime functions with newer ones, and none of
    %   their names differs in JSON.
    %
    %   See also protogen.runtime.jsonScalarText, protogen.runtime.jsonScalarValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
    end

    try
        names = feval(className + ".jsonNames");
    catch exception
        if string(exception.identifier) ~= "MATLAB:UndefinedFunction"
            rethrow(exception);
        end
        names = dictionary(strings(1, 0), strings(1, 0));
    end
end
