function value = canonical(value, isIgnoringUnknown)
    %CANONICAL  Form of a decoded message in which equal content compares equal.
    %
    %   value = interop.canonical(value, isIgnoringUnknown) prepares a message
    %   struct for isequal:
    %   - floating-point values become their bits, so that -0 differs from 0
    %     and NaN equals NaN (all NaN get the same bits first);
    %   - dictionaries become a struct of sorted keys and their values, so
    %     that the order of insertion does not matter;
    %   - empty arrays become the text "<empty CLASS>", so that a row and a
    %     column of no elements compare equal, while [] (not set) still
    %     differs from an empty uint8 array (bytes set to "");
    %   - with ISIGNORINGUNKNOWN, the field unknownFields becomes "<ignored>",
    %     because JSON cannot carry unknown fields.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        value
        isIgnoringUnknown (1,1) logical = false
    end

    import interop.canonical

    if isstruct(value)
        if isempty(value)
            value = "<empty struct>";
            return
        end
        names = string(fieldnames(value))';
        converted = cell(numel(value), numel(names));
        for idxElement = 1:numel(value)
            for idxName = 1:numel(names)
                name = names(idxName);
                if name == "unknownFields" && isIgnoringUnknown
                    converted{idxElement, idxName} = "<ignored>";
                else
                    converted{idxElement, idxName} = canonical(value(idxElement).(name), isIgnoringUnknown);
                end
            end
        end
        result = cell2struct(converted, cellstr(names), 2);
        value = reshape(result, [], 1);
    elseif isa(value, "dictionary")
        if ~isConfigured(value) || numEntries(value) == 0
            value = "<empty map>";
            return
        end
        [mapKeys, order] = sort(keys(value));
        mapValues = values(value);
        mapValues = mapValues(order);
        if iscell(mapValues)
            mapValues = cellfun(@(element) canonical(element, isIgnoringUnknown), mapValues, UniformOutput=false);
        else
            mapValues = canonical(mapValues, isIgnoringUnknown);
        end
        value = struct("mapKeys", canonical(mapKeys), "mapValues", {mapValues});
    elseif isempty(value) && ~isstring(value)
        value = "<empty " + class(value) + ">";
    elseif isfloat(value)
        value(isnan(value)) = NaN;
        if isa(value, "single")
            value = typecast(reshape(value, 1, []), "uint32");
        else
            value = typecast(reshape(double(value), 1, []), "uint64");
        end
    elseif isnumeric(value) || islogical(value)
        value = reshape(value, 1, []);
    elseif isstring(value)
        value = reshape(value, 1, []);
    end
end
