function plan = buildfile
    %BUILDFILE  Build plan of matlab-protobuf.
    %
    %   buildtool check      runs the Code Analyzer on the toolbox and the tests
    %   buildtool test       runs all tests
    %   buildtool            runs both
    %   buildtool coverage   runs all tests and writes build/coverage/summary.md,
    %                        the share of the statements that the tests run,
    %                        and build/coverage/codecov.json, the same by line
    %                        for Codecov
    %   buildtool benchmark  measures the performance tests and writes
    %                        build/benchmark/summary.md, their running times
    %   buildtool package    writes the toolbox file into build/release
    %
    %   The tests add the toolbox to the path themselves. GeneratorTest needs
    %   the protocol buffer compiler protoc and is skipped without it.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    import matlab.buildtool.Task
    import matlab.buildtool.tasks.CodeIssuesTask
    import matlab.buildtool.tasks.TestTask

    plan = buildplan();
    % Warnings fail the build as well: several rules of the project are warnings.
    plan("check") = CodeIssuesTask(["toolbox", "tests", "buildfile.m"], WarningThreshold=0);
    plan("test") = TestTask("tests");
    plan("coverage") = Task(Description="Run the tests and report the statement coverage", ...
        Actions=@reportCoverage);
    plan("benchmark") = Task(Description="Measure the running times of the performance tests", ...
        Actions=@reportBenchmark);
    plan("package") = Task(Description="Package the toolbox file", Actions=@packageToolbox);
    plan.DefaultTasks = ["check", "test"];
end

function packageToolbox(context)
    %PACKAGETOOLBOX  Write the toolbox file of the current version.
    %   Writes build/release/protocol-buffers-for-matlab-<version>.mltbx, the
    %   file that installs the toolbox in MATLAB. It holds the folder toolbox,
    %   the license and the third-party notices. The version is the one that
    %   protogen.version returns; the build reads it from the text of that
    %   function, because the toolbox is not on its path.
    %
    %   The identifier names the toolbox for the Add-On Manager of MATLAB: a
    %   newer file with the same identifier replaces the installed one. It
    %   must never change.
    %
    %   File Exchange shows the summary and the description of the file of
    %   the latest release. The file names the tags of the toolbox as well.

    arguments
        context (1,1) matlab.buildtool.TaskContext
    end

    identifier = "f48de68d-a923-479f-8c27-2dd11d21ffa2";
    rootFolder = string(context.Plan.RootFolder);
    source = fileread(fullfile(rootFolder, "toolbox", "+protogen", "version.m"));
    number = regexp(string(source), "number = ""(\d+\.\d+\.\d+)"";", "tokens", "once");
    if isempty(number)
        error("buildfile:package:noVersion", "toolbox/+protogen/version.m names no version of three numbers.");
    end

    % The file is built from a copy, so that license and notices lie in the toolbox.
    releaseFolder = fullfile(rootFolder, "build", "release");
    stagingFolder = fullfile(releaseFolder, "staging");
    if isfolder(stagingFolder)
        rmdir(stagingFolder, "s");
    end
    copyfile(fullfile(rootFolder, "toolbox"), stagingFolder);
    copyfile(fullfile(rootFolder, "LICENSE"), stagingFolder);
    copyfile(fullfile(rootFolder, "THIRD_PARTY_NOTICES.txt"), stagingFolder);

    options = matlab.addons.toolbox.ToolboxOptions(stagingFolder, identifier);
    options.ToolboxName = "Protocol Buffers for MATLAB";
    options.ToolboxVersion = number;
    options.AuthorName = "merschel";
    % The short name is in the summary, so that the search of File Exchange
    % finds the toolbox under "protobuf" even without its tags.
    options.Summary = "Code generator and runtime for Protocol Buffers (protobuf) in plain MATLAB code";
    options.Description = "Turns .proto files into MATLAB classes that read and write the binary encoding " ...
        + "and the JSON mapping of Protocol Buffers: proto2, proto3 and the editions 2023, 2024 and 2026. " ...
        + "A message is a plain struct. " ...
        + "The generated code needs base MATLAB only, no Java, Python, MEX files or toolboxes. " ...
        + "Generating code needs protoc, the protocol buffer compiler, which is not part of this toolbox.";
    % A toolbox file names its tags since R2026b. With every release whose
    % file named none, File Exchange lost the tags that were added on its page.
    % The list names all that the toolbox supports, and nothing else, e.g. not
    % gRPC. "code generation" is missing on purpose: on File Exchange it stands
    % for C code that is generated from MATLAB or Simulink.
    if isprop(options, "Tags")
        options.Tags = [ ...
            "protobuf", "protocol buffers", "proto2", "proto3", "protobuf editions", "protoc", ...
            "code generator", "serialization", "deserialization", "binary format", "json", ...
            "data exchange", "interoperability"];
    end
    options.MinimumMatlabRelease = "R2022b";
    options.ToolboxMatlabPath = stagingFolder;
    options.OutputFile = fullfile(releaseFolder, "protocol-buffers-for-matlab-" + number + ".mltbx");
    matlab.addons.toolbox.packageToolbox(options);
    fprintf("Wrote %s\n", options.OutputFile);
end

function reportBenchmark(context)
    %REPORTBENCHMARK  Measure the performance tests and write their running times.
    %   Runs tests/PerformanceTest.m as performance test, five samples per
    %   test after one run to warm up, and writes the median time of each
    %   into build/benchmark/summary.md. The times depend on the machine;
    %   they are for comparing two states of the code on the same one. The
    %   task fails if a test fails.

    arguments
        context (1,1) matlab.buildtool.TaskContext
    end

    import matlab.perftest.TimeExperiment

    rootFolder = string(context.Plan.RootFolder);
    suite = testsuite(fullfile(rootFolder, "tests", "PerformanceTest.m"));
    experiment = TimeExperiment.withFixedSampleSize(5, NumWarmups=1);
    results = run(experiment, suite);
    if ~all([results.Valid])
        error("buildfile:benchmark:failed", "A performance test failed: %s.", ...
            join(string({results(~[results.Valid]).Name}), ", "));
    end

    summary = sampleSummary(results);
    names = erase(string(summary.Name), "PerformanceTest/");
    rows = "| " + names + " | " + compose("%.1f", 1000 * summary.Median) + " | " ...
        + compose("%.1f", 1000 * summary.Min) + " | " + compose("%.1f", 1000 * summary.Max) + " |";
    lines = [
        "## Running times"
        ""
        "Median, shortest and longest of five runs of every performance test on its larger input,"
        "with MATLAB " + version("-release") + " on " + computer("arch") + ". See tests/PerformanceTest.m for the inputs."
        ""
        "| Test | Median in ms | Shortest | Longest |"
        "|---|---:|---:|---:|"
        rows
        ];
    outputFolder = fullfile(rootFolder, "build", "benchmark");
    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end
    writelines(lines, fullfile(outputFolder, "summary.md"), Encoding="UTF-8");
    disp(join(lines, newline));
end

function reportCoverage(context)
    %REPORTCOVERAGE  Run all tests and write the statement coverage of the toolbox.
    %   Writes build/coverage/summary.md, a Markdown text with the coverage of
    %   the generator and of the runtime and with the statements that no test
    %   runs. The descriptor classes are generated code and are not counted.
    %   Writes the same result by line into build/coverage/codecov.json, which
    %   the CI passes on to Codecov.
    %   The task fails if a test fails. It runs all tests but the performance
    %   tests.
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
    % The performance tests compare running times, which mean nothing while
    % the profiler runs: it slows down loops far more than vectorized code.
    suite = testsuite(fullfile(rootFolder, "tests"));
    suite = suite(~startsWith(string({suite.Name}), "PerformanceTest/"));
    results = runner.run(suite);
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
    lineReports = strings(nFiles, 1);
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
        lineReports(idxFile) = join("""" + startLines + """:" + double(isCovered), ",");
    end
    isCounted = ~startsWith(names, "+descriptor/");
    lines = coverageText(names(isCounted), nStatements(isCounted), nCovered(isCounted), missedLines(isCounted));

    outputFolder = fullfile(rootFolder, "build", "coverage");
    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end
    writelines(lines, fullfile(outputFolder, "summary.md"), Encoding="UTF-8");
    % The custom format of Codecov: for every file the numbers of the lines, 1
    % for a line that ran and 0 for one that did not. The style of the project
    % allows one statement per line, so lines and statements are the same.
    isReported = isCounted & nStatements > 0;
    fileReports = """toolbox/+protogen/" + names(isReported) + """:{" + lineReports(isReported) + "}";
    writelines("{""coverage"":{" + join(fileReports, "," + newline) + "}}", ...
        fullfile(outputFolder, "codecov.json"), Encoding="UTF-8");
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
