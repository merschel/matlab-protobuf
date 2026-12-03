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
    %     <case>.error    why MATLAB could not read or write a valid case
    %     <case>.verdict  "accept", or "reject" and the error identifier,
    %                     for cases that may be invalid
    %
    %   The other languages then read these files, see interop.checkLanguage
    %   for the opposite direction.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        referenceFolder (1,1) string
        outputFolder (1,1) string
        runtimeNamespace (1,1) string = "demo.runtime"
    end

    import interop.readManifest
    import interop.readMessage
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
            try
                readMessage(referenceFile, className, testCase.format);
                verdict = "accept";
            catch exception
                verdict = "reject " + exception.identifier;
            end
            writeBytes(target + ".verdict", unicode2native(char(verdict), "UTF-8"));
            continue
        end
        try
            message = readMessage(referenceFile, className, testCase.format);
            bytes = feval(className + ".encode", message);
            text = feval(className + ".toJson", message);
        catch exception
            writeBytes(target + ".error", unicode2native(char(exception.identifier + ": " + exception.message), "UTF-8"));
            continue
        end
        writeBytes(target + ".binpb", bytes);
        writeBytes(target + ".json", unicode2native(char(text), "UTF-8"));
    end
end
