function files = readDescriptorSet(bytes)
    %READDESCRIPTORSET  Decode the proto files of a FileDescriptorSet.
    %
    %   files = readDescriptorSet(bytes) decodes the binary FileDescriptorSet
    %   that protoc writes with --descriptor_set_out and returns its files as
    %   column of FileDescriptorProto structs.
    %
    %   The classes in protogen.descriptor do the decoding. They are generated
    %   from google/protobuf/descriptor.proto by this generator. If they do not
    %   exist yet, a reader written by hand takes over, which knows just enough
    %   of the format to generate them, see bootstrapDescriptorSet.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
    end

    import protogen.internal.bootstrapDescriptorSet

    if isempty(which("protogen.descriptor.FileDescriptorSet"))
        fileSet = bootstrapDescriptorSet(bytes);
    else
        fileSet = protogen.descriptor.FileDescriptorSet.decode(bytes);
    end
    files = fileSet.file;
end
