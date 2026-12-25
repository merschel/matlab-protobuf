function result = checkCorpus(corpus, protoPath, protoFiles, outputFolder, protoc)
    %CHECKCORPUS  Generate code for a collection of proto files and try it.
    %
    %   result = schematest.checkCorpus(corpus, protoPath, protoFiles,
    %   outputFolder, protoc) translates the PROTOFILES, names relative to the
    %   first folder of PROTOPATH, with the PROTOC that is named, and writes
    %   the classes into OUTPUTFOLDER, which is emptied first. CORPUS is the
    %   name of the collection for the report. The runtime gets the namespace
    %   schematest.generated. OUTPUTFOLDER must exist and be on the path, so
    %   that the classes can be tried.
    %
    %   1. Every file is translated on its own, so that a file that cannot be
    %      translated does not hide the others.
    %   2. The files that could be translated are translated in one call,
    %      which also finds names that collide between files.
    %   3. The Code Analyzer checks the generated code with the rules of the
    %      project, which apply to folders below the project folder. The
    %      naming rules are left out, because the names come from the schema.
    %   4. Every generated class is tried, see tryClass. This needs the
    %      functions fuzz.* in the folder tests on the path.
    %
    %   RESULT is a struct with the fields
    %     corpus      name of the collection
    %     nFiles      number of proto files
    %     nClasses    number of generated classes without the runtime
    %     problems    table with the columns step, subject, identifier and
    %                 detail, one row per problem
    %
    %   See also schematest.report.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        corpus (1,1) string
        protoPath (1,:) string
        protoFiles (1,:) string
        outputFolder (1,1) string
        protoc (1,1) string
    end

    runtimeNamespace = "schematest.generated";
    emptyFolder(outputFolder);
    nFiles = numel(protoFiles);
    problems = cell(nFiles, 1);
    isTranslated = false(1, nFiles);
    for idxFile = 1:nFiles
        try
            protogen.generate(fullfile(protoPath(1), protoFiles(idxFile)), OutputFolder=outputFolder, ...
                ProtoPath=protoPath, Protoc=protoc, RuntimeNamespace=runtimeNamespace);
            isTranslated(idxFile) = true;
        catch exception
            problems{idxFile} = problemRow("generate one file", protoFiles(idxFile), exception);
        end
    end
    problems = [problems; cell(2, 1)];
    try
        protogen.generate(fullfile(protoPath(1), protoFiles(isTranslated)), OutputFolder=outputFolder, ...
            ProtoPath=protoPath, Protoc=protoc, RuntimeNamespace=runtimeNamespace);
    catch exception
        problems{nFiles + 1} = problemRow("generate all files", corpus, exception);
    end

    issues = codeIssues(outputFolder);
    % The names of classes and fields are those of the schema, which need not
    % follow the naming rules of this project.
    found = issues.Issues(~startsWith(string(issues.Issues.CheckID), "naming."), :);
    if ~isempty(found)
        shown = found(1:min(20, height(found)), :);
        problems{nFiles + 2} = table(repmat("code analyzer", height(shown), 1), string(shown.Location), ...
            string(shown.CheckID), string(shown.Description), VariableNames=["step", "subject", "identifier", "detail"]);
    end

    % The folder was written after it was put on the path.
    rehash;
    classNames = generatedClasses(outputFolder, runtimeNamespace);
    nClasses = numel(classNames);
    classProblems = cell(nClasses, 1);
    for idxClass = 1:nClasses
        classProblems{idxClass} = tryClass(classNames(idxClass));
    end

    result.corpus = corpus;
    result.nFiles = nFiles;
    result.nClasses = nClasses;
    result.problems = vertcat(emptyProblems(), problems{:}, classProblems{:});
end

function emptyFolder(folder)
    %EMPTYFOLDER  Remove what a folder holds, but keep the folder.
    %   Removing the folder itself would take it off the path.

    arguments
        folder (1,1) string
    end

    listing = dir(folder);
    listing = listing(~ismember({listing.name}, {'.', '..'}));
    for idxEntry = 1:numel(listing)
        entry = fullfile(listing(idxEntry).folder, listing(idxEntry).name);
        if listing(idxEntry).isdir
            rmdir(entry, "s");
        else
            delete(entry);
        end
    end
end

function problems = tryClass(className)
    %TRYCLASS  Call every static method of a generated class.

    arguments
        className (1,1) string
    end

    problems = emptyProblems();
    try
        names = string(methods(className));
        if ismember("decode", names)
            tryMessage(className);
        elseif ismember("fromName", names)
            tryEnum(className);
        elseif ismember("rpcs", names)
            feval(className + ".rpcs");
        else
            error("schematest:checkCorpus:unknownClass", "The class is neither message nor enum nor service.");
        end
    catch exception
        problems = problemRow("try class", className, exception);
    end
end

function tryMessage(className)
    %TRYMESSAGE  Call every method of a message class, with a new message and with filled ones.
    %   The new message is read field by field, filled with its defaults,
    %   written and read. Messages with random fields then pass through the
    %   binary encoding and JSON; they run the code for embedded messages, maps
    %   and lists, which an empty message does not reach. A message without one
    %   of its required fields cannot be encoded, which is no problem.

    arguments
        className (1,1) string
    end

    message = feval(className + ".new");
    info = feval(className + ".schema");
    for name = reshape(string({info.fields.name}), 1, [])
        feval(className + ".get", message, name);
    end
    feval(className + ".withDefaults", message);
    % JSON need not give the same message back: a new Value is written as null.
    feval(className + ".fromJson", feval(className + ".toJson", message));
    try
        written = feval(className + ".encode", message);
        if ~isequal(feval(className + ".encode", feval(className + ".decode", written)), written)
            error("schematest:checkCorpus:unstable", "The encoding of the new message changes when it is read.");
        end
    catch exception
        if string(exception.identifier) ~= "protobuf:message:missingRequired"
            rethrow(exception);
        end
    end

    % A stream of its own for every class, so that the messages do not depend
    % on the other classes of the collection.
    stream = RandStream("mt19937ar", Seed=1);
    nMessages = 2;
    for idxMessage = 1:nMessages
        % The levels end at four, so one that starts at three embeds one level of messages.
        filled = fuzz.randomMessage(className, stream, 3);
        problem = fuzz.checkRoundTrip(className, filled);
        if ~ismember(problem, ["", "invalid"])
            error("schematest:checkCorpus:roundTrip", "%s", problem);
        end
    end
end

function tryEnum(className)
    %TRYENUM  Call every method of an enum class; its names and numbers must belong together.

    arguments
        className (1,1) string
    end

    declared = feval(className + ".values");
    names = keys(declared);
    numbers = feval(className + ".fromName", names);
    % Several names may share a number; toName then returns one of them.
    shown = feval(className + ".toName", numbers);
    if ~isequal(numbers, declared(names)) || ~isequal(feval(className + ".fromName", shown), numbers)
        error("schematest:checkCorpus:enumNames", "The names and numbers of the enum do not belong together.");
    end
    feval(className + ".jsonNames");
end

function classNames = generatedClasses(outputFolder, runtimeNamespace)
    %GENERATEDCLASSES  Names of the classes below a folder, without the runtime functions.

    arguments
        outputFolder (1,1) string
        runtimeNamespace (1,1) string
    end

    listing = dir(fullfile(outputFolder, "**", "*.m"));
    classNames = strings(numel(listing), 1);
    for idxFile = 1:numel(listing)
        relative = extractAfter(fullfile(listing(idxFile).folder, listing(idxFile).name), strlength(outputFolder) + 1);
        % +a/+b/Name.m is the class a.b.Name.
        classNames(idxFile) = erase(replace(extractBefore(relative, strlength(relative) - 1), filesep, "."), "+");
    end
    classNames = classNames(~startsWith(classNames, runtimeNamespace + "."));
end

function problems = problemRow(step, subject, exception)
    %PROBLEMROW  One row of the table of problems for an error.

    arguments
        step (1,1) string
        subject (1,1) string
        exception (1,1) MException
    end

    lines = splitlines(string(exception.message));
    detail = join(lines(1:min(3, end)), " ");
    problems = table(step, subject, string(exception.identifier), detail, ...
        VariableNames=["step", "subject", "identifier", "detail"]);
end

function problems = emptyProblems()
    %EMPTYPROBLEMS  Table of problems without rows.

    problems = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...
        VariableNames=["step", "subject", "identifier", "detail"]);
end
