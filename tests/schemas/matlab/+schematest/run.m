function results = run(collections, summaryFile)
    %RUN  Try the generator with every collection of public proto files.
    %
    %   results = schematest.run(collections) calls schematest.checkCorpus for
    %   every element of COLLECTIONS, the struct array of schematest.corpora,
    %   writes the report of schematest.report to build/schemas/summary.md,
    %   prints it and returns the results as struct array. The output folders
    %   of the collections must be on the path:
    %
    %     collections = schematest.corpora();
    %     addpath(collections.outputFolder);
    %     schematest.run(collections);
    %
    %   schematest.run(collections, summaryFile) names the file of the report.
    %
    %   See also schematest.corpora, schematest.checkCorpus, schematest.report.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        collections (:,1) struct
        summaryFile (1,1) string = ""
    end

    import schematest.checkCorpus
    import schematest.report

    if summaryFile == ""
        % The output folders are build/schemas/generated/<name>.
        summaryFile = fullfile(fileparts(fileparts(collections(1).outputFolder)), "summary.md");
    end
    nCollections = numel(collections);
    parts = cell(nCollections, 1);
    for idxCollection = 1:nCollections
        collection = collections(idxCollection);
        parts{idxCollection} = checkCorpus(collection.name, collection.protoPath, collection.protoFiles, ...
            collection.outputFolder, collection.protoc);
    end
    results = vertcat(parts{:});
    lines = report(results);
    writelines(lines, summaryFile, Encoding="UTF-8");
    disp(join(lines, newline));
end
