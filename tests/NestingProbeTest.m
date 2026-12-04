classdef NestingProbeTest < matlab.unittest.TestCase
    %NESTINGPROBETEST  Probe whether a class and a namespace may share a name.
    %
    %   A nested type of a schema could become a class in a namespace that is
    %   named like the class of the enclosing message: Outer.Inner would be
    %   the class Inner in +Outer, next to Outer.m. This test writes such
    %   classes and calls them in the ways that the generator, the runtime
    %   and the tests call generated classes.
    %
    %   The test is a probe for the releases and systems of the CI and is
    %   not meant to stay. It prints what it finds as a notice of GitHub
    %   Actions, so that the result can be read without the log.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    methods (Test)
        function classAndNamespaceShareName(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            % Outer, Outer.Inner and Outer.Inner.Deep: two levels of nesting.
            NestingProbeTest.writeClass(fullfile(folder, "+probe"), "Outer", "new", "Outer");
            NestingProbeTest.writeClass(fullfile(folder, "+probe", "+Outer"), "Inner", "new", "Outer.Inner");
            NestingProbeTest.writeClass(fullfile(folder, "+probe", "+Outer", "+Inner"), "Deep", "new", "Outer.Inner.Deep");
            % A class with a static method that is named like a nested type.
            NestingProbeTest.writeClass(fullfile(folder, "+probe"), "Clash", "Inner", "method of Clash");
            NestingProbeTest.writeClass(fullfile(folder, "+probe", "+Clash"), "Inner", "new", "Clash.Inner");
            testCase.applyFixture(PathFixture(folder));

            facts = [
                "call Outer", NestingProbeTest.outcome(@() probe.Outer.new())
                "call Outer.Inner", NestingProbeTest.outcome(@() probe.Outer.Inner.new())
                "call Outer.Inner.Deep", NestingProbeTest.outcome(@() probe.Outer.Inner.Deep.new())
                "feval Outer.Inner", NestingProbeTest.outcome(@() feval("probe.Outer.Inner.new")) %#ok<FVAL> the runtime calls generated classes by their name
                "feval Outer.Inner.Deep", NestingProbeTest.outcome(@() feval("probe.Outer.Inner.Deep.new")) %#ok<FVAL> the runtime calls generated classes by their name
                "str2func Outer.Inner", NestingProbeTest.outcome(@() feval(str2func("probe.Outer.Inner.new")))
                "which Outer", string(~isempty(which("probe.Outer")))
                "which Outer.Inner", string(~isempty(which("probe.Outer.Inner")))
                "exist Outer.Inner", string(exist("probe.Outer.Inner", "class"))
                "methods Outer.Inner", NestingProbeTest.outcome(@() join(sort(string(methods("probe.Outer.Inner"))), ","))
                "clash: Clash.Inner.new", NestingProbeTest.outcome(@() probe.Clash.Inner.new())
                "clash: Clash.Inner", NestingProbeTest.outcome(@() probe.Clash.Inner())
                ];
            % One line: GitHub Actions turns it into a notice of the job.
            fprintf("::notice title=Nesting probe, MATLAB %s on %s::%s\n", version("-release"), computer("arch"), ...
                join(facts(:, 1) + " = " + facts(:, 2), " | "));

            expected = dictionary(["call Outer", "call Outer.Inner", "call Outer.Inner.Deep", "feval Outer.Inner", ...
                "feval Outer.Inner.Deep", "str2func Outer.Inner", "which Outer", "which Outer.Inner", ...
                "exist Outer.Inner"], ["Outer", "Outer.Inner", "Outer.Inner.Deep", "Outer.Inner", ...
                "Outer.Inner.Deep", "Outer.Inner", "true", "true", "8"]);
            for idxFact = 1:size(facts, 1)
                if isKey(expected, facts(idxFact, 1))
                    testCase.verifyEqual(facts(idxFact, 2), expected(facts(idxFact, 1)), facts(idxFact, 1));
                end
            end
        end
    end

    methods (Static, Access = private)
        function writeClass(folder, className, methodName, text)
            %WRITECLASS  Write a class with one static method that returns a text.
            arguments
                folder (1,1) string
                className (1,1) string
                methodName (1,1) string
                text (1,1) string
            end

            if ~isfolder(folder)
                mkdir(folder);
            end
            writelines(["classdef " + className; "    methods (Static)"; ...
                "        function text = " + methodName + "()"; "            text = """ + text + """;"; ...
                "        end"; "    end"; "end"], fullfile(folder, className + ".m"));
        end

        function text = outcome(action)
            %OUTCOME  What a function returns as text, or the identifier of its error.
            arguments
                action (1,1) function_handle
            end

            try
                text = string(action());
            catch exception
                text = "ERROR " + string(exception.identifier);
            end
        end
    end
end
