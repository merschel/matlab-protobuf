function map = mapFromEntries(map, entries, defaultValue)
    %MAPFROMENTRIES  Add decoded map entries to a dictionary.
    %
    %   map = mapFromEntries(map, entries, defaultValue) inserts the ENTRIES of
    %   a map field, a struct array with the fields key and value, into the
    %   dictionary MAP. A later entry replaces an earlier one with the same
    %   key, as the protobuf encoding specifies.
    %
    %   DEFAULTVALUE replaces the value of an entry without value. It is the
    %   default message for maps of messages and [] otherwise, because all
    %   other values already have their default.
    %
    %   Values of the type bytes are stored as cells, because a dictionary
    %   needs values of one size.
    %
    %   See also protogen.runtime.mapToEntries.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        map (1,1) dictionary
        entries (:,1) struct
        defaultValue
    end

    nEntries = numel(entries);
    if nEntries == 0
        return
    end
    entryKeys = reshape([entries.key], [], 1);
    if isstruct(defaultValue)
        entryValues = repmat(defaultValue, nEntries, 1);
        for idxEntry = 1:nEntries
            if ~isempty(entries(idxEntry).value)
                entryValues(idxEntry) = entries(idxEntry).value;
            end
        end
    elseif isa(entries(1).value, "uint8")
        entryValues = reshape({entries.value}, [], 1);
    else
        entryValues = reshape([entries.value], [], 1);
    end
    map(entryKeys) = entryValues;
end
