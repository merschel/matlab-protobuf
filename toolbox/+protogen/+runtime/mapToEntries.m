function entries = mapToEntries(map)
    %MAPTOENTRIES  Entries of a dictionary for the encoding of a map field.
    %
    %   entries = mapToEntries(map) returns a struct column with the fields key
    %   and value, one element per entry of the dictionary MAP in the order of
    %   insertion. Values that are stored as cells (bytes) are unpacked.
    %
    %   See also protogen.runtime.mapFromEntries.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        map (1,1) dictionary
    end

    if ~isConfigured(map) || numEntries(map) == 0
        entries = struct("key", cell(0, 1), "value", cell(0, 1));
        return
    end
    mapKeys = keys(map);
    mapValues = values(map);
    if ~iscell(mapValues)
        mapValues = num2cell(mapValues);
    end
    entries = struct("key", num2cell(mapKeys), "value", mapValues);
end
