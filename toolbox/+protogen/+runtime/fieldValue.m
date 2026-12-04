function value = fieldValue(className, message, name)
    %FIELDVALUE  Value of a field of a message, or its default value if the field is not set.
    %
    %   value = fieldValue(className, message, name) returns the field NAME
    %   of MESSAGE, a message of the generated class CLASSNAME. If the field
    %   has presence and is not set, i.e. is [], the result is what the field
    %   stands for: the field defaultValue of schema() for a scalar field,
    %   and a new message for a message field. Other implementations return
    %   the same from the getter of a field.
    %
    %   This also holds for a member of a oneof that is not set, unlike in
    %   fillDefaults, which must keep the case of the oneof visible in the
    %   message. MESSAGE may lack fields like a message that is passed to
    %   encode. NAME is the name of the field of the struct; another name
    %   throws protobuf:message:unknownField.
    %
    %   The generated method get calls this function.
    %
    %   See also protogen.runtime.fillDefaults.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        className (1,1) string
        message (1,1) struct
        name (1,1) string
    end

    import protogen.runtime.mergeDefaults

    info = feval(className + ".schema");
    % A message without fields has no names to compare with.
    idxField = find([info.fields.name, strings(1, 0)] == name, 1);
    if isempty(idxField)
        error("protobuf:message:unknownField", "The message %s has no field ""%s"".", info.fullName, name);
    end
    field = info.fields(idxField);
    message = mergeDefaults(message, feval(className + ".new"));
    value = message.(name);
    % An empty bytes field that is set is a uint8, not [].
    if field.hasPresence && isempty(value) && isa(value, "double")
        if field.type == "message"
            value = feval(field.className + ".new");
        else
            value = field.defaultValue;
        end
    end
end
