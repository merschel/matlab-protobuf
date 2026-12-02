function protoc = findProtoc(preferred)
    %FINDPROTOC  Locate the protocol buffer compiler protoc.
    %
    %   protoc = findProtoc() returns the file or the name on the system path
    %   that starts protoc. It tries, in this order: the environment variable
    %   PROTOC, protoc on the system path, and the usual installation folders
    %   of Homebrew and /usr/local. MATLAB started from the desktop often
    %   lacks the path of a shell, hence the explicit folders.
    %
    %   protoc = findProtoc(preferred) returns PREFERRED if it runs, and does
    %   not look for another one if it does not: who names a protoc wants this
    %   one, e.g. the version that the descriptor classes were made with.
    %
    %   Throws protogen:protoc:notFound if none of them runs.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        preferred (1,1) string = ""
    end

    import protogen.internal.shellQuote

    if preferred ~= ""
        [status, ~] = system(shellQuote(preferred) + " --version");
        if status ~= 0
            error("protogen:protoc:notFound", ...
                "%s, the protoc that was named, does not run. Check the path, or leave it out to search for protoc.", ...
                preferred);
        end
        protoc = preferred;
        return
    end
    candidates = [string(getenv("PROTOC")), "protoc", ...
        "/opt/homebrew/bin/protoc", "/usr/local/bin/protoc", "/usr/bin/protoc"];
    candidates = candidates(candidates ~= "");
    for candidate = candidates
        [status, ~] = system(shellQuote(candidate) + " --version");
        if status == 0
            protoc = candidate;
            return
        end
    end
    error("protogen:protoc:notFound", ...
        "protoc was not found. Install the protocol buffer compiler " ...
        + "(https://protobuf.dev/installation/) or name it with the option Protoc.");
end
