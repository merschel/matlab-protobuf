function plan = buildfile
    %BUILDFILE  Build plan of matlab-protobuf.
    %
    %   buildtool check      runs the Code Analyzer on the toolbox and the tests
    %   buildtool test       runs all tests
    %   buildtool            runs both
    %   buildtool coverage   runs all tests and writes build/coverage/summary.md,
    %                        the share of the statements that the tests run
    %
    %   The tests add the toolbox to the path themselves. GeneratorTest needs
    %   the protocol buffer compiler protoc and is skipped without it.

    import matlab.buildtool.Task
    import matlab.buildtool.tasks.CodeIssuesTask
    import matlab.buildtool.tasks.TestTask

    plan = buildplan();
    % Warnings fail the build as well: several rules of the project are warnings.
    plan("check") = CodeIssuesTask(["toolbox", "tests", "buildfile.m"], WarningThreshold=0);
    plan("test") = TestTask("tests");
    plan("coverage") = Task(Description="Run the tests and report the statement coverage", ...
        Actions=@reportCoverage);
    plan.DefaultTasks = ["check", "test"];
end

function reportCoverage(context)
    %REPORTCOVERAGE  Run all tests and write the statement coverage of the toolbox.
    %   Writes build/coverage/summary.md, a Markdown text with the coverage of
    %   the generator and of the runtime and with the statements that no test
    %   runs. The descriptor classes are generated code and are not counted.
    %   The task fails if a test fails.
    %
    %   Generated code calls a copy of the runtime in a namespace of its own,
    %   see copyRuntime in generate.m, so the coverage plugin alone would
    %   report most of the runtime as untested. The profiler therefore records
    %   the lines that run in the copies. They are the lines of the originals,
    %   because the copy only replaces the name of the namespace; a statement
    %   counts as run if the line on which it starts ran in a copy.

    arguments
        context (1,1) matlab.buildtool.TaskContext
    end

    import matlab.unittest.TestRunner
    import matlab.unittest.plugins.CodeCoveragePlugin
    import matlab.unittest.plugins.codecoverage.CoverageResult

    rootFolder = string(context.Plan.RootFolder);
    toolboxFolder = fullfile(rootFolder, "toolbox");
    coverageFormat = CoverageResult;
    runner = TestRunner.withTextOutput;
    runner.addPlugin(CodeCoveragePlugin.forFolder(toolboxFolder, IncludingSubfolders=true, ...
        Producing=coverageFormat));
    profile("clear");
    profile("on");
    stopProfiler = onCleanup(@() profile("off"));
    results = runner.run(testsuite(fullfile(rootFolder, "tests")));
    profile("off");
    assertSuccess(results);

    profiled = profile("info");
    [copyNames, copyLines] = linesOfRuntimeCopies(profiled.FunctionTable, toolboxFolder);
    measured = coverageFormat.Result;
    nFiles = numel(measured);
    names = strings(nFiles, 1);
    nStatements = zeros(nFiles, 1);
    nCovered = zeros(nFiles, 1);
    missedLines = cell(nFiles, 1);
    for idxFile = 1:nFiles
        file = string(measured(idxFile).Filename);
        names(idxFile) = replace(extractAfter(file, strlength(fullfile(toolboxFolder, "+protogen")) + 1), filesep, "/");
        [~, description] = coverageSummary(measured(idxFile), "statement");
        statements = description.statement;
        if isempty(statements)
            continue
        end
        locations = [statements.SourceLocation];
        startLines = [locations.StartLine]';
        isCovered = [statements.ExecutionCount]' > 0;
        [folder, name] = fileparts(file);
        if endsWith(folder, "+runtime")
            isCovered = isCovered | ismember(startLines, vertcat(copyLines{copyNames == name}));
        end
        nStatements(idxFile) = numel(statements);
        nCovered(idxFile) = nnz(isCovered);
        missedLines{idxFile} = unique(startLines(~isCovered));
    end
    isCounted = ~startsWith(names, "+descriptor/");
    lines = coverageText(names(isCounted), nStatements(isCounted), nCovered(isCounted), missedLines(isCounted));

    outputFolder = fullfile(rootFolder, "build", "coverage");
    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end
    writelines(lines, fullfile(outputFolder, "summary.md"), Encoding="UTF-8");
    disp(join(lines, newline));
end

function [copyNames, copyLines] = linesOfRuntimeCopies(functionTable, toolboxFolder)
    %LINESOFRUNTIMECOPIES  Lines that ran in the copies of the runtime functions.
    %   FUNCTIONTABLE is the table of the profiler. COPYNAMES holds the name
    %   of a runtime function for every entry of a file in a folder +runtime
    %   outside of TOOLBOXFOLDER, COPYLINES the numbers of the lines that ran.

    arguments
        functionTable (:,1) struct
        toolboxFolder (1,1) string
    end

    files = string({functionTable.FileName})';
    [folders, copyNames] = fileparts(files);
    % typeRegistry is no copy: the generator writes it anew for every output.
    isCopy = endsWith(folders, "+runtime") & ~startsWith(files, toolboxFolder) & copyNames ~= "typeRegistry";
    copyNames = copyNames(isCopy);
    copyLines = cell(nnz(isCopy), 1);
    idxCopies = find(isCopy);
    for idxCopy = 1:numel(idxCopies)
        copyLines{idxCopy} = functionTable(idxCopies(idxCopy)).ExecutedLines(:, 1);
    end
end

function lines = coverageText(names, nStatements, nCovered, missedLines)
    %COVERAGETEXT  Markdown text with the coverage of the parts and the missed statements.
    %   NAMES are the files relative to toolbox/+protogen with forward
    %   slashes, MISSEDLINES the line numbers of their statements that did
    %   not run. Returns a string column.

    arguments
        names (:,1) string
        nStatements (:,1) double
        nCovered (:,1) double
        missedLines (:,1) cell
    end

    percent = @(nPart, nWhole) compose("%.1f %%", 100 * nPart / max(nWhole, 1));
    row = @(label, isPart) "| " + label + " | " + sum(nStatements(isPart)) + " | " + sum(nCovered(isPart)) ...
        + " | " + percent(sum(nCovered(isPart)), sum(nStatements(isPart))) + " |";
    isRuntime = startsWith(names, "+runtime/");
    lines = [
        "## Statement coverage"
        ""
        "The tests run **" + percent(sum(nCovered), sum(nStatements)) + "** of the statements of the toolbox (" ...
            + sum(nCovered) + " of " + sum(nStatements) + "). The descriptor classes are generated code and not counted."
        ""
        "| Part | Statements | Run by a test | Coverage |"
        "|---|---:|---:|---:|"
        row("Generator (`generate.m`, `plugin.m`, `+internal`)", ~isRuntime)
        row("Runtime (`+runtime`)", isRuntime)
        ""
        ];
    idxMissed = find(nCovered < nStatements);
    if isempty(idxMissed)
        lines = [lines; "Every statement runs in a test."];
        return
    end
    missedRows = strings(numel(idxMissed), 1);
    for idxRow = 1:numel(idxMissed)
        idxFile = idxMissed(idxRow);
        missedRows(idxRow) = "| `" + names(idxFile) + "` | " + join(string(missedLines{idxFile}), ", ") + " |";
    end
    lines = [
        lines
        "Statements that no test runs:"
        ""
        "| File | Lines |"
        "|---|---|"
        missedRows
        ];
end
