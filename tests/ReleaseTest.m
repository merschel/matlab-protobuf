classdef ReleaseTest < matlab.unittest.TestCase
    %RELEASETEST  Tests of what a release consists of besides the code.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    properties
        % Folder of the project.
        ProjectFolder (1,1) string
    end

    methods (TestClassSetup)
        function addToolboxToPath(testCase)
            import matlab.unittest.fixtures.PathFixture
            testCase.ProjectFolder = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(PathFixture(fullfile(testCase.ProjectFolder, "toolbox")));
        end
    end

    methods (Test)
        function versionHasThreeNumbers(testCase)
            % The version of a toolbox file consists of numbers only.
            testCase.verifyMatches(protogen.version(), "^\d+\.\d+\.\d+$");
        end

        function changelogStartsWithTheVersion(testCase)
            % The first version that CHANGELOG.md describes is the current
            % one: the release takes its notes from there.
            lines = readlines(fullfile(testCase.ProjectFolder, "CHANGELOG.md"));
            headings = lines(startsWith(lines, "## "));

            testCase.assertNotEmpty(headings, "CHANGELOG.md describes no version.");
            testCase.verifyEqual(extractAfter(headings(1), "## "), protogen.version());
        end

        function buildReadsTheSameVersion(testCase)
            % The build cannot call a function of the toolbox, which is not on
            % its path, so it reads the version from the text of version.m.
            % Its pattern must find the number that the function returns.
            source = fileread(fullfile(testCase.ProjectFolder, "toolbox", "+protogen", "version.m"));
            found = regexp(string(source), "number = ""(\d+\.\d+\.\d+)"";", "tokens", "once");

            testCase.verifyEqual(found, protogen.version());
        end
    end
end
