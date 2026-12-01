function value = valueOr(container, name, default)
    %VALUEOR  Field of a message struct, or a default if it is not set.
    %
    %   value = valueOr(container, name, default) returns container.(name)
    %   unless CONTAINER is not a scalar struct, has no such field or the field
    %   is empty; then it returns DEFAULT. Fields with presence are [] in a
    %   decoded message when they are not set.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        container
        name (1,1) string
        default
    end

    value = default;
    if isstruct(container) && isscalar(container) && isfield(container, name) && ~isempty(container.(name))
        value = container.(name);
    end
end
