function rejectMissing(texts)
    %REJECTMISSING  Reject text that holds the value missing.
    %
    %   rejectMissing(texts) throws protobuf:message:invalidValue if an element
    %   of TEXTS, the value of a string field, is missing. Protocol buffers
    %   have no such value. It often comes from empty cells of a table, and
    %   writing it as empty text would hide that something is missing.
    %
    %   TEXTS is a string array, a cell array of text or a char array.
    %
    %   See also protogen.runtime.checkSingular, protogen.runtime.writeRepeated.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        texts
    end

    if any(ismissing(string(texts)), "all")
        error("protobuf:message:invalidValue", "A string field must hold text, not the value missing.");
    end
end
