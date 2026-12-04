function number = version()
    %VERSION  Version of Protocol Buffers for MATLAB.
    %
    %   number = protogen.version() returns the version of the toolbox as
    %   string, e.g. "1.0.0". The parts are major, minor and patch of semantic
    %   versioning; README.md says what stays compatible within a major
    %   version.
    %
    %   This function is the one place that names the version. The build
    %   takes the version of the toolbox file from it, and CHANGELOG.md
    %   describes every version.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    number = "1.0.0";
end
