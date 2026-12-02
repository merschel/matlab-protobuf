function protoc = findProtoc(preferred)
    %FINDPROTOC  Locate the protocol buffer compiler protoc.
    %
    %   protoc = findProtoc(preferred) returns the command that starts protoc.
    %   It tries, in this order: PREFERRED if it is not "", the environment
    %   variable PROTOC, protoc on the system path, and the usual installation
    %   folders of Homebrew and /usr/local. MATLAB started from the desktop
    %   often lacks the path of a shell, hence the explicit folders.
    %
    %   Throws protogen:protoc:notFound if none of them runs.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        preferred (1,1) string = ""
    end

    import protogen.internal.shellQuote

    candidates = [preferred, string(getenv("PROTOC")), "protoc", ...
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
