function lines = report(results)
    %REPORT  Markdown text with the results of schematest.checkCorpus.
    %
    %   lines = schematest.report(results) returns a string column with a
    %   table of the collections (files, files that were translated, classes,
    %   classes that work) and, per collection, the problems grouped by step
    %   and error identifier with one example each.
    %
    %   See also schematest.run.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        results (:,1) struct
    end

    nResults = numel(results);
    rows = strings(nResults, 1);
    details = cell(nResults, 1);
    for idxResult = 1:nResults
        result = results(idxResult);
        problems = result.problems;
        nRejected = nnz(problems.step == "generate one file");
        nBroken = nnz(problems.step == "try class");
        rows(idxResult) = "| " + join([result.corpus, result.nFiles, result.nFiles - nRejected, result.nClasses, ...
            result.nClasses - nBroken, nnz(problems.step == "code analyzer")], " | ") + " |";
        details{idxResult} = problemLines(result.corpus, problems);
    end
    lines = [
        "## Public schemas"
        ""
        "| Collection | Proto files | translated | Classes | work | Code Analyzer issues |"
        "|---|---:|---:|---:|---:|---:|"
        rows
        vertcat(details{:})
        ];
end

function lines = problemLines(corpus, problems)
    %PROBLEMLINES  Lines that list the problems of one collection by cause.

    arguments
        corpus (1,1) string
        problems table
    end

    lines = strings(0, 1);
    if isempty(problems)
        return
    end
    [groups, steps, identifiers] = findgroups(problems.step, problems.identifier);
    rows = strings(numel(steps), 1);
    for idxGroup = 1:numel(steps)
        idxFirst = find(groups == idxGroup, 1);
        detail = replace(problems.detail(idxFirst), "|", "\|");
        if strlength(detail) > 200
            detail = extractBefore(detail, 200) + "...";
        end
        rows(idxGroup) = "| " + join([steps(idxGroup), "`" + identifiers(idxGroup) + "`", nnz(groups == idxGroup), ...
            "`" + problems.subject(idxFirst) + "`: " + detail], " | ") + " |";
    end
    lines = [
        ""
        "Problems of " + corpus + ":"
        ""
        "| Step | Identifier | Number | Example |"
        "|---|---|---:|---|"
        rows
        ];
end
