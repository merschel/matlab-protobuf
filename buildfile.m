function plan = buildfile
    %BUILDFILE  Build plan of matlab-protobuf.
    %
    %   buildtool check   runs the Code Analyzer on the toolbox and the tests
    %   buildtool test    runs all tests
    %   buildtool         runs both
    %
    %   The tests add the toolbox to the path themselves. GeneratorTest needs
    %   the protocol buffer compiler protoc and is skipped without it.

    import matlab.buildtool.tasks.CodeIssuesTask
    import matlab.buildtool.tasks.TestTask

    plan = buildplan();
    % Warnings fail the build as well: several rules of the project are warnings.
    plan("check") = CodeIssuesTask(["toolbox", "tests", "buildfile.m"], WarningThreshold=0);
    plan("test") = TestTask("tests");
    plan.DefaultTasks = ["check", "test"];
end
