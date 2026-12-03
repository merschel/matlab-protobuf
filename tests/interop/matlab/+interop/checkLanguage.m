function nFailures = checkLanguage(referenceFolder, languageFolder, language, resultFile, runtimeNamespace)
    %CHECKLANGUAGE  Let MATLAB read what another language wrote and compare.
    %
    %   nFailures = interop.checkLanguage(referenceFolder, languageFolder,
    %   language, resultFile, runtimeNamespace) reads, for every case of the
    %   manifest in REFERENCEFOLDER, the files that the program of LANGUAGE
    %   wrote into LANGUAGEFOLDER (see interop.writeFiles for their names):
    %
    %   - <case>.binpb is decoded and compared with MATLAB's own reading of
    %     the reference input. A case with a reread type is decoded with it as
    %     well and compared with the reference read the same way.
    %   - <case>.json is read with fromJson and compared in the same way,
    %     without unknown fields, which JSON cannot carry.
    %   - <case>.verdict of a case that may be invalid is compared with
    %     MATLAB's own acceptance or rejection.
    %
    %   RESULTFILE receives one tab-separated line per comparison:
    %   language, direction, format, case, status, detail. The status is
    %   PASS, FAIL (MATLAB reads something else, or cannot read it), ERROR
    %   (MATLAB cannot read the reference itself), SKIP (the language wrote
    %   nothing), AGREE or DIFFER (verdicts). NFAILURES counts FAIL, ERROR
    %   and DIFFER.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        referenceFolder (1,1) string
        languageFolder (1,1) string
        language (1,1) string
        resultFile (1,1) string
        runtimeNamespace (1,1) string = "demo.runtime"
    end

    import interop.canonical
    import interop.firstDifference
    import interop.readManifest
    import interop.readMessage

    registry = feval(runtimeNamespace + ".typeRegistry");
    cases = readManifest(referenceFolder);
    direction = language + "->matlab";
    rows = cell(numel(cases), 1);
    for idxCase = 1:numel(cases)
        testCase = cases(idxCase);
        className = registry(testCase.message);
        referenceFile = fullfile(referenceFolder, testCase.name + "." + testCase.format);
        written = fullfile(languageFolder, testCase.name);
        caseRows = strings(0, 1);
        if ~testCase.isValid
            [matlabVerdict, ~] = verdictOf(referenceFile, className, testCase.format);
            if ~isfile(written + ".verdict")
                caseRows = line("verdict", "SKIP", "no verdict of " + language);
            else
                languageVerdict = strip(string(fileread(written + ".verdict")));
                status = "DIFFER";
                if extractBefore(languageVerdict + " ", " ") == extractBefore(matlabVerdict + " ", " ")
                    status = "AGREE";
                end
                caseRows = line("verdict", status, language + "=" + languageVerdict + "; matlab=" + matlabVerdict);
            end
            rows{idxCase} = caseRows;
            continue
        end
        try
            expected = readMessage(referenceFile, className, testCase.format);
        catch exception
            rows{idxCase} = line("all", "ERROR", "matlab cannot read the reference: " + oneLine(exception));
            continue
        end
        if isfile(written + ".error")
            caseRows = line("all", "SKIP", language + " cannot read the reference: " + strip(string(fileread(written + ".error"))));
        end
        if isfile(written + ".binpb")
            caseRows = [caseRows; compareFile(written + ".binpb", className, "binpb", expected, false, "binpb")]; %#ok<AGROW> at most four lines per case
            if testCase.reread ~= "" && testCase.format == "binpb"
                % The expected side is MATLAB in the middle: it reads the
                % reference, writes it and reads that as the reread type.
                % Closed enums may reorder repeated values on the way, as the
                % specification allows; the other language does the same.
                rereadClass = registry(testCase.reread);
                rereadExpected = feval(rereadClass + ".decode", feval(className + ".encode", expected));
                caseRows = [caseRows; compareFile(written + ".binpb", rereadClass, "binpb", rereadExpected, false, "binpb-reread")]; %#ok<AGROW> at most four lines per case
            end
        end
        if isfile(written + ".json")
            caseRows = [caseRows; compareFile(written + ".json", className, "json", expected, true, "json")]; %#ok<AGROW> at most four lines per case
        end
        if isempty(caseRows)
            caseRows = line("all", "SKIP", language + " wrote nothing");
        end
        rows{idxCase} = caseRows;
    end
    allRows = vertcat(rows{:});
    writelines(allRows, resultFile, Encoding="UTF-8");
    statuses = extractBetween(allRows, direction + char(9) + wildcardPattern + char(9) + wildcardPattern + char(9), char(9));
    nFailures = nnz(ismember(statuses, ["FAIL", "ERROR", "DIFFER"]));

    function text = line(format, status, detail)
        % One result line for the current case.
        text = join([language, direction, format, testCase.name, status, replace(detail, [string(newline), string(char(9))], " ")], char(9));
    end

    function text = compareFile(file, fileClass, format, expected, isIgnoringUnknown, label)
        % Read FILE and compare it with EXPECTED.
        try
            [actual, note] = readMessage(file, fileClass, format);
        catch exception
            text = line(label, "FAIL", "matlab rejects it: " + oneLine(exception));
            return
        end
        difference = firstDifference(canonical(expected, isIgnoringUnknown), canonical(actual, isIgnoringUnknown));
        if difference == ""
            text = line(label, "PASS", note);
        else
            text = line(label, "FAIL", difference);
        end
    end
end

function [verdict, exception] = verdictOf(referenceFile, className, format)
    %VERDICTOF  "accept", or "reject" and the identifier, for an input that may be invalid.

    arguments
        referenceFile (1,1) string
        className (1,1) string
        format (1,1) string
    end

    import interop.readMessage

    exception = [];
    try
        readMessage(referenceFile, className, format);
        verdict = "accept";
    catch exception
        verdict = "reject " + exception.identifier;
    end
end

function text = oneLine(exception)
    %ONELINE  Identifier and the first line of the message of an error.

    arguments
        exception (1,1) MException
    end

    text = exception.identifier + ": " + extractBefore(string(exception.message) + newline, newline);
end
