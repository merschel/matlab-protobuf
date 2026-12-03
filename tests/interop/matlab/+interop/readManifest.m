function cases = readManifest(referenceFolder)
    %READMANIFEST  Cases of the interop tests as written by build_reference.py.
    %
    %   cases = interop.readManifest(referenceFolder) reads manifest.tsv in
    %   REFERENCEFOLDER and returns a struct column with the fields name,
    %   message, format ("binpb" or "json"), isValid (false for cases that
    %   only compare acceptance and rejection) and reread (a second message
    %   type, or "").

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        referenceFolder (1,1) string
    end

    lines = readlines(fullfile(referenceFolder, "manifest.tsv"), Encoding="UTF-8");
    lines = lines(strlength(lines) > 0);
    lines = lines(2:end);
    nCases = numel(lines);
    cases = repmat(struct("name", "", "message", "", "format", "", "isValid", true, "reread", ""), nCases, 1);
    for idxCase = 1:nCases
        columns = split(lines(idxCase), char(9));
        cases(idxCase).name = columns(1);
        cases(idxCase).message = columns(2);
        cases(idxCase).format = columns(3);
        cases(idxCase).isValid = columns(4) == "yes";
        if columns(5) ~= "-"
            cases(idxCase).reread = columns(5);
        end
    end
end
