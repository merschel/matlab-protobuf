function writeFiles(referenceFolder, outputFolder, runtimeNamespace)
    %WRITEFILES  Let MATLAB read every reference input and write it again.
    %
    %   interop.writeFiles(referenceFolder, outputFolder, runtimeNamespace)
    %   reads every case of the manifest in REFERENCEFOLDER with the
    %   generated classes, whose runtime functions are in RUNTIMENAMESPACE,
    %   and writes into OUTPUTFOLDER, as every language does:
    %
    %     <case>.binpb    the message, encoded by MATLAB
    %     <case>.json     the message, written as JSON by MATLAB
    %     <case>.error    why MATLAB could not read a valid case
    %     <case>.binpb.error, <case>.json.error
    %                     why MATLAB could not write a message that it read
    %     <case>.verdict  "accept", or "reject" and the error identifier,
    %                     for cases that may be invalid
    %
    %   The other languages then read these files, see interop.checkLanguage
    %   for the opposite direction. Their programs expect a case in both
    %   formats or not at all, so a case that MATLAB cannot write in one of
    %   them is left out in the other as well. compare.py reports it as FAIL.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        referenceFolder (1,1) string
        outputFolder (1,1) string
        runtimeNamespace (1,1) string = "demo.runtime"
    end

    import interop.readManifest
    import interop.readMessage
    import interop.verdictOf
    import protogen.internal.writeBytes

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end
    registry = feval(runtimeNamespace + ".typeRegistry");
    cases = readManifest(referenceFolder);
    for idxCase = 1:numel(cases)
        testCase = cases(idxCase);
        className = registry(testCase.message);
        referenceFile = fullfile(referenceFolder, testCase.name + "." + testCase.format);
        target = fullfile(outputFolder, testCase.name);
        if ~testCase.isValid
            verdict = verdictOf(referenceFile, className, testCase.format);
            writeBytes(target + ".verdict", unicode2native(char(verdict), "UTF-8"));
            continue
        end
        try
            message = readMessage(referenceFile, className, testCase.format);
        catch exception
            writeError(target + ".error", exception);
            continue
        end
        [isEncoded, bytes] = callOrReport(className + ".encode", message, target + ".binpb.error");
        [isText, text] = callOrReport(className + ".toJson", message, target + ".json.error");
        if isEncoded && isText
            writeBytes(target + ".binpb", bytes);
            writeBytes(target + ".json", unicode2native(char(text), "UTF-8"));
        end
    end
end

function [isDone, result] = callOrReport(method, message, errorFile)
    %CALLORREPORT  Result of a static method for a message, or its error in a file.

    arguments
        method (1,1) string
        message (1,1) struct
        errorFile (1,1) string
    end

    isDone = false;
    result = [];
    try
        result = feval(method, message);
        isDone = true;
    catch exception
        writeError(errorFile, exception);
    end
end

function writeError(errorFile, exception)
    %WRITEERROR  Write identifier and text of an error into a file.

    arguments
        errorFile (1,1) string
        exception (1,1) MException
    end

    import protogen.internal.writeBytes

    writeBytes(errorFile, unicode2native(char(exception.identifier + ": " + exception.message), "UTF-8"));
end
