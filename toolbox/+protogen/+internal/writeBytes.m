function writeBytes(filename, bytes)
    %WRITEBYTES  Write a uint8 array as content of a file.
    %
    %   writeBytes(filename, bytes) creates or replaces the file FILENAME with
    %   the bytes BYTES.
    %
    %   Throws protogen:generate:fileNotWritable if the file cannot be written.
    %
    %   See also protogen.internal.readBytes.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        filename (1,1) string
        bytes (1,:) uint8
    end

    fileId = fopen(filename, "w");
    if fileId < 0
        error("protogen:generate:fileNotWritable", "The file %s cannot be written.", filename);
    end
    closeFile = onCleanup(@() fclose(fileId));
    fwrite(fileId, bytes);
end
