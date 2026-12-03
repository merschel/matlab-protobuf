function message = mergeDefaults(message, defaults)
    %MERGEDEFAULTS  Add the fields that a message struct is missing.
    %
    %   message = mergeDefaults(message, defaults) copies every field of
    %   DEFAULTS that MESSAGE does not have. The generated encode methods call
    %   it, so that a message may be built with only the fields of interest.
    %   Fields of MESSAGE that DEFAULTS does not have throw
    %   protobuf:message:unknownField, because they are most likely misspelled.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        message (1,1) struct
        defaults (1,1) struct
    end

    given = fieldnames(message);
    expected = fieldnames(defaults);
    if isequal(given, expected)
        % A decoded message or one of new() has all fields: nothing to merge.
        return
    end
    names = string(expected)';
    given = string(given)';
    isUnknown = ~ismember(given, names);
    if any(isUnknown)
        error("protobuf:message:unknownField", "The message has no field ""%s"".", given(find(isUnknown, 1)));
    end
    for name = names
        if ~isfield(message, name)
            message.(name) = defaults.(name);
        end
    end
end
