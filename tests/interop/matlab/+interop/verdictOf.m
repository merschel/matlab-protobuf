function verdict = verdictOf(referenceFile, className, format)
    %VERDICTOF  "accept", or "reject" and the error identifier, for an input that may be invalid.
    %
    %   verdict = interop.verdictOf(referenceFile, className, format) reads
    %   REFERENCEFILE, whose FORMAT is "binpb" or "json", with the generated
    %   class CLASSNAME.
    %
    %   See also interop.readMessage, interop.writeFiles, interop.checkLanguage.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        referenceFile (1,1) string
        className (1,1) string
        format (1,1) string
    end

    import interop.readMessage

    try
        readMessage(referenceFile, className, format);
        verdict = "accept";
    catch exception
        verdict = "reject " + exception.identifier;
    end
end
