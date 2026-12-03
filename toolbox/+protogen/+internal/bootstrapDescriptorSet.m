function fileSet = bootstrapDescriptorSet(bytes)
    %BOOTSTRAPDESCRIPTORSET  Decode a FileDescriptorSet without generated code.
    %
    %   fileSet = bootstrapDescriptorSet(bytes) decodes the parts of a binary
    %   FileDescriptorSet that are needed to generate code for
    %   google/protobuf/descriptor.proto itself. The result has the layout of
    %   the generated class protogen.descriptor.FileDescriptorSet, restricted
    %   to these parts; fields that are not set are [].
    %
    %   The generator normally reads descriptor sets with the classes in
    %   protogen.descriptor, which it generated from descriptor.proto. This
    %   function is only needed to create these classes for the first time or
    %   after they were deleted, see the section Development of README.md. It
    %   reads neither features nor services, so readDescriptorSet uses it for
    %   descriptor.proto alone.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
    end

    fileSet = struct();
    fileSet.file = readEach(locate(bytes), 1, @readFile);
end

function file = readFile(located)
    %READFILE  FileDescriptorProto.

    arguments
        located (1,1) struct
    end

    file = struct();
    file.name = scalar(located, 1, "string");
    file.package = scalar(located, 2, "string");
    file.message_type = readEach(located, 4, @readMessage);
    file.enum_type = readEach(located, 5, @readEnum);
    file.syntax = scalar(located, 12, "string");
    file.edition = scalar(located, 14, "enum");
end

function message = readMessage(located)
    %READMESSAGE  DescriptorProto.

    arguments
        located (1,1) struct
    end

    message = struct();
    message.name = scalar(located, 1, "string");
    message.field = readEach(located, 2, @readField);
    message.nested_type = readEach(located, 3, @readMessage);
    message.enum_type = readEach(located, 4, @readEnum);
    message.oneof_decl = readEach(located, 8, @(oneof) struct("name", {scalar(oneof, 1, "string")}));
    message.options = readLast(located, 7, @(options) struct("map_entry", {scalar(options, 7, "bool")}));
end

function field = readField(located)
    %READFIELD  FieldDescriptorProto.

    arguments
        located (1,1) struct
    end

    field = struct();
    field.name = scalar(located, 1, "string");
    field.number = scalar(located, 3, "int32");
    field.label = scalar(located, 4, "enum");
    field.type = scalar(located, 5, "enum");
    field.type_name = scalar(located, 6, "string");
    field.default_value = scalar(located, 7, "string");
    field.oneof_index = scalar(located, 9, "int32");
    field.json_name = scalar(located, 10, "string");
    field.proto3_optional = scalar(located, 17, "bool");
    field.options = readLast(located, 8, @(options) struct("packed", {scalar(options, 2, "bool")}));
end

function enum = readEnum(located)
    %READENUM  EnumDescriptorProto.

    arguments
        located (1,1) struct
    end

    enum = struct();
    enum.name = scalar(located, 1, "string");
    enum.value = readEach(located, 2, ...
        @(value) struct("name", {scalar(value, 1, "string")}, "number", {scalar(value, 2, "int32")}));
end

function items = readEach(located, number, reader)
    %READEACH  Decode all occurrences of a repeated message field.

    arguments
        located (1,1) struct
        number (1,1) double
        reader (1,1) function_handle
    end

    idxItems = find(located.numbers == number & located.wireTypes == 2);
    nItems = numel(idxItems);
    parts = cell(nItems, 1);
    for idxItem = 1:nItems
        idxField = idxItems(idxItem);
        parts{idxItem} = reader(locate(located.bytes(located.idxStarts(idxField):located.idxEnds(idxField))));
    end
    if nItems == 0
        items = struct.empty(0, 1);
    else
        items = vertcat(parts{:});
    end
end

function item = readLast(located, number, reader)
    %READLAST  Decode a singular message field, or return [] if it is absent.

    arguments
        located (1,1) struct
        number (1,1) double
        reader (1,1) function_handle
    end

    items = readEach(located, number, reader);
    if isempty(items)
        item = [];
    else
        item = items(end);
    end
end

function located = locate(bytes)
    %LOCATE  Encoded message together with the positions of its fields.

    arguments
        bytes (1,:) uint8
    end

    import protogen.runtime.splitFields

    located = struct();
    located.bytes = bytes;
    [located.numbers, located.wireTypes, located.idxStarts, located.idxEnds] = splitFields(bytes);
end

function value = scalar(located, number, type)
    %SCALAR  Value of a singular field, or [] if the field is absent.

    arguments
        located (1,1) struct
        number (1,1) double
        type (1,1) string
    end

    import protogen.runtime.readScalar

    value = [];
    idxField = find(located.numbers == number, 1, "last");
    if ~isempty(idxField)
        value = readScalar([], located.bytes, located.idxStarts(idxField), ...
            located.idxEnds(idxField), located.wireTypes(idxField), type);
    end
end
