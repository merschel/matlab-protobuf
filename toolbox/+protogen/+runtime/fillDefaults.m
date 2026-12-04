function message = fillDefaults(className, message)
    %FILLDEFAULTS  Fill the fields of a message that are not set with their default values.
    %
    %   message = fillDefaults(className, message) returns MESSAGE, a message
    %   of the generated class CLASSNAME, with the default value of the schema
    %   in every scalar field that has presence and is not set, i.e. that is
    %   []. The default is the field defaultValue of schema(). Embedded
    %   messages that are set are filled alike: single ones, the elements of
    %   repeated fields and the values of maps.
    %
    %   Message fields that are not set stay []: filling them would not end
    %   for a message that contains itself. The members of a oneof stay []
    %   as well, because the one that is set tells which case the message
    %   holds. MESSAGE may lack fields like a message that is passed to
    %   encode; they are added.
    %
    %   The generated method withDefaults calls this function.
    %
    %   See also protogen.runtime.mergeDefaults.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        message (1,1) struct
    end

    % The function calls itself for embedded messages.
    import protogen.runtime.fillDefaults
    import protogen.runtime.mergeDefaults

    info = feval(className + ".schema");
    message = mergeDefaults(message, feval(className + ".new"));
    for idxField = 1:numel(info.fields)
        field = info.fields(idxField);
        current = message.(field.name);
        if field.isMap
            if field.valueType == "message" && isConfigured(current) && numEntries(current) > 0
                entryKeys = keys(current);
                entryValues = values(current);
                filled = cell(numel(entryValues), 1);
                for idxEntry = 1:numel(entryValues)
                    filled{idxEntry} = fillDefaults(field.className, entryValues(idxEntry));
                end
                message.(field.name) = dictionary(entryKeys, vertcat(filled{:}));
            end
        elseif field.type == "message"
            % One message, the elements of a repeated field, or none. The
            % results are collected, because a message that lacked fields
            % has more of them afterwards.
            nItems = numel(current);
            filled = cell(nItems, 1);
            for idxItem = 1:nItems
                filled{idxItem} = fillDefaults(field.className, current(idxItem));
            end
            if nItems > 0
                message.(field.name) = vertcat(filled{:});
            end
        elseif field.hasPresence && field.oneof == "" && isempty(current) && isa(current, "double")
            % An empty bytes field that is set is a uint8, not [].
            message.(field.name) = field.defaultValue;
        end
    end
end
