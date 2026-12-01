function registry = typeRegistry()
    %TYPEREGISTRY  MATLAB classes of the generated messages by their proto name.
    %
    %   registry = typeRegistry() returns a dictionary from the full proto name
    %   of a message to the name of its MATLAB class. This is the empty
    %   registry of the generator itself; in generated code, the generator
    %   replaces this function by one that lists the generated messages.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    registry = dictionary(string.empty(0, 1), string.empty(0, 1));
end
