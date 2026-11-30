function bytes = readBytes(filename)
    %READBYTES  Content of a file as uint8 row.
    %
    %   bytes = readBytes(filename) returns the bytes of the file FILENAME.
    %
    %   Throws protogen:generate:fileNotFound if the file cannot be read.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        filename (1,1) string
    end

    fileId = fopen(filename, "r");
    if fileId < 0
        error("protogen:generate:fileNotFound", "The file %s cannot be read.", filename);
    end
    closeFile = onCleanup(@() fclose(fileId));
    bytes = fread(fileId, [1, Inf], "*uint8");
end
