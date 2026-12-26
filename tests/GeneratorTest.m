classdef GeneratorTest < matlab.unittest.TestCase
    %GENERATORTEST  Compare the generated code with the reference implementation.
    %
    %   The class generates code for the schemas in tests/protos and compares
    %   it with the files in tests/reference, which the Python library of
    %   protocol buffers wrote for the messages in tests/protos/*.textproto
    %   (see tests/tools/make_reference.py). The generated code must decode
    %   the reference encoding, write the same bytes and read the reference
    %   JSON.
    %
    %   Generating code needs protoc; the tests are skipped without it. A
    %   protoc in build/protoc-<version>/bin of the project is preferred to
    %   the installed one. The schemas in the editions 2024 and 2026 need
    %   protoc 32 and 36; their tests are skipped with an older protoc.
    %
    %   All comparisons are exact, because both encodings are lossless.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    properties (TestParameter)
        % Reference message: name of its files and its generated class.
        Reference = struct( ...
            "alltypes", struct("File", "alltypes", "Class", "demo.alltypes.AllTypes"), ...
            "legacy", struct("File", "legacy", "Class", "demo.legacy.Legacy"), ...
            "newer", struct("File", "newer", "Class", "demo.legacy.NewerLegacy"), ...
            "modern", struct("File", "modern", "Class", "demo.modern.Modern"), ...
            "wellknown", struct("File", "wellknown", "Class", "demo.wellknown.WellKnown"), ...
            "edition2024", struct("File", "edition2024", "Class", "demo.edition2024.Newer"), ...
            "edition2026", struct("File", "edition2026", "Class", "demo.edition2026.Newer"))
        % Numbers of google.protobuf.Edition of the editions after 2023.
        NewerEdition = struct("edition2024", 1001, "edition2026", 1002)
        % Classes that the fuzzing fills with random values.
        FuzzClass = struct( ...
            "alltypes", "demo.alltypes.AllTypes", ...
            "legacy", "demo.legacy.Legacy", ...
            "newer", "demo.legacy.NewerLegacy", ...
            "modern", "demo.modern.Modern", ...
            "wellknown", "demo.wellknown.WellKnown", ...
            "maps", "demo.maps.Maps", ...
            "texts", "demo.presence.Texts", ...
            "blobs", "demo.presence.Blobs", ...
            "escapes", "demo.escapes.Escapes", ...
            "edition2024", "demo.edition2024.Newer", ...
            "edition2026", "demo.edition2026.Newer")
    end

    properties
        % Folder tests of the project.
        TestsFolder (1,1) string
        % Command that starts the protoc of the tests.
        Protoc (1,1) string
        % Output of protoc --version, e.g. "libprotoc 36.2".
        ProtocVersion (1,1) string
        % Proto files that the code was generated for.
        ProtoFiles (1,:) string
        % Folder that holds the generated code.
        OutputFolder (1,1) string
    end

    methods (TestClassSetup)
        function generateCode(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture

            testCase.TestsFolder = fileparts(mfilename("fullpath"));
            testCase.applyFixture(PathFixture(fullfile(fileparts(testCase.TestsFolder), "toolbox")));
            % The functions of the fuzzing are in tests/+fuzz.
            testCase.applyFixture(PathFixture(testCase.TestsFolder));
            % Of several unpacked versions, the one that the descriptor classes
            % were made with is used; a listing of all would be sorted by name,
            % which puts 4.25 behind 36.2.
            madeWith = strip(readlines(fullfile(testCase.TestsFolder, "reference", "descriptor-protoc.txt")));
            buildFolder = fullfile(fileparts(testCase.TestsFolder), "build");
            bundled = dir(fullfile(buildFolder, "protoc-" + extractAfter(madeWith(1), "libprotoc "), "bin", "protoc*"));
            if isempty(bundled)
                bundled = dir(fullfile(buildFolder, "protoc-*", "bin", "protoc*"));
            end
            try
                if isempty(bundled)
                    testCase.Protoc = protogen.internal.findProtoc();
                else
                    testCase.Protoc = protogen.internal.findProtoc(fullfile(bundled(end).folder, bundled(end).name));
                end
            catch err
                % Only a missing protoc skips the tests; any other error is a bug.
                if string(err.identifier) ~= "protogen:protoc:notFound"
                    rethrow(err);
                end
                testCase.Protoc = "";
            end
            % A runner of the CI downloads protoc. There it must not be missing,
            % because skipped tests would leave the build green.
            if string(getenv("GITHUB_ACTIONS")) == "true"
                testCase.assertNotEqual(testCase.Protoc, "", ...
                    "The runner must provide protoc, see .github/download-protoc.sh.");
            end
            testCase.assumeNotEqual(testCase.Protoc, "", "protoc is not installed.");
            [~, versionText] = system(protogen.internal.shellQuote(testCase.Protoc) + " --version");
            testCase.ProtocVersion = strip(string(versionText));
            majorVersion = double(extract(testCase.ProtocVersion, digitsPattern));

            names = ["alltypes", "legacy", "modern", "wellknown", "escapes", "maps", "presence", "defaults"];
            if majorVersion(1) >= 32
                names(end + 1) = "edition2024";
            end
            if majorVersion(1) >= 36
                names = [names, "edition2026", "enumnames"];
            end
            % The code gets a folder of its own, so that the Code Analyzer
            % configuration of the project can be put next to it, see
            % generatedCodeHasNoCodeIssues.
            testCase.OutputFolder = fullfile(testCase.applyFixture(TemporaryFolderFixture).Folder, "generated");
            testCase.ProtoFiles = fullfile(testCase.TestsFolder, "protos", names + ".proto");
            protogen.generate(testCase.ProtoFiles, OutputFolder=testCase.OutputFolder, ...
                RuntimeNamespace="demo.runtime", Protoc=testCase.Protoc);
            testCase.applyFixture(PathFixture(testCase.OutputFolder));
        end
    end

    methods (Test)
        function encodesLikeReference(testCase, Reference) %#ok<naming.variable.casing> must match the name of the TestParameter property
            testCase.assumeGenerated(Reference.Class);
            bytes = testCase.referenceBytes(Reference.File);

            message = feval(Reference.Class + ".decode", bytes);

            testCase.verifyEqual(feval(Reference.Class + ".encode", message), bytes);
        end

        function readsReferenceJson(testCase, Reference) %#ok<naming.variable.casing> must match the name of the TestParameter property
            testCase.assumeGenerated(Reference.Class);
            expected = feval(Reference.Class + ".decode", testCase.referenceBytes(Reference.File));
            text = testCase.referenceJson(Reference.File);

            % The reference JSON of legacy holds an extension, which is unknown here.
            message = feval(Reference.Class + ".fromJson", text, IgnoreUnknownFields=true);

            % JSON cannot carry the fields that the schema does not know.
            expected.unknownFields = zeros(1, 0, "uint8");
            testCase.verifyEqual(message, expected);
        end

        function jsonSurvivesRoundTrip(testCase, Reference) %#ok<naming.variable.casing> must match the name of the TestParameter property
            testCase.assumeGenerated(Reference.Class);
            message = feval(Reference.Class + ".decode", testCase.referenceBytes(Reference.File));
            message.unknownFields = zeros(1, 0, "uint8");

            compact = feval(Reference.Class + ".toJson", message);
            pretty = feval(Reference.Class + ".toJson", message, PrettyPrint=true);

            testCase.verifyEqual(feval(Reference.Class + ".fromJson", compact), message);
            testCase.verifyEqual(feval(Reference.Class + ".fromJson", pretty), message);
            testCase.verifyGreaterThan(count(pretty, newline), 5);
            testCase.verifyEqual(count(compact, newline), 0);
        end

        function decodesScalars(testCase)
            message = demo.alltypes.AllTypes.decode(testCase.referenceBytes("alltypes"));

            testCase.verifyEqual(message.f_double, 1.5);
            testCase.verifyEqual(message.f_float, single(-2.25));
            testCase.verifyEqual(message.f_int32, int32(-42));
            testCase.verifyEqual(message.f_int64, intmin("int64"));
            testCase.verifyEqual(message.f_uint32, intmax("uint32"));
            testCase.verifyEqual(message.f_uint64, intmax("uint64"));
            testCase.verifyEqual(message.f_sint32, intmin("int32"));
            testCase.verifyEqual(message.f_sint64, intmax("int64"));
            testCase.verifyEqual(message.f_fixed32, intmax("uint32"));
            testCase.verifyEqual(message.f_fixed64, intmax("uint64"));
            testCase.verifyEqual(message.f_sfixed32, int32(-1));
            testCase.verifyEqual(message.f_sfixed64, intmin("int64"));
            testCase.verifyEqual(message.f_bool, true);
            testCase.verifyEqual(message.f_string, "Grüße, 世界");
            testCase.verifyEqual(message.f_bytes, uint8([0 1 255]));
            testCase.verifyEqual(message.f_color, int32(5));
            testCase.verifyEqual(message.f_mode, int32(-1));
            testCase.verifyEqual(message.f_far, int32(5));
            testCase.verifyEqual(message.end_, int32(6));
        end

        function decodesMessagesAndRepeatedFields(testCase)
            message = demo.alltypes.AllTypes.decode(testCase.referenceBytes("alltypes"));

            testCase.verifyEqual(message.f_nested.label, "root");
            testCase.verifySize(message.f_nested.children, [2, 1]);
            testCase.verifyEqual(message.f_nested.children(1).children(1).label, "leaf");
            testCase.verifyEqual(message.f_time.seconds, int64(1700000000));
            testCase.verifyEqual([message.r_nested.id]', int32([1; 0; 0]));
            testCase.verifyEqual(message.r_double, [0.5; -1e300]);
            testCase.verifyEqual(message.r_int64, [int64(0); int64(-1); intmax("int64")]);
            testCase.verifyEqual(message.r_uint64, [uint64(1); intmax("uint64")]);
            testCase.verifyEqual(message.r_sint32, [int32(-1); int32(1); intmin("int32")]);
            testCase.verifyEqual(message.r_bool, [true; false; true]);
            testCase.verifyEqual(message.r_string, ["a"; ""; "ß"]);
            testCase.verifyEqual(message.r_bytes, {uint8(1); zeros(1, 0, "uint8")});
            testCase.verifyEqual(message.r_color, int32([1; 0; 5]));
            testCase.verifyEqual(message.r_unpacked, int32([3; -4]));
        end

        function distinguishesUnsetFromDefault(testCase)
            message = demo.alltypes.AllTypes.decode(testCase.referenceBytes("alltypes"));
            fresh = demo.alltypes.AllTypes.new();

            % Optional fields are set although they hold their default value.
            testCase.verifyEqual(message.o_int32, int32(0));
            testCase.verifyEqual(message.o_string, "");
            testCase.verifyEqual(message.o_bool, false);
            testCase.verifyEmpty(fresh.o_int32);
            testCase.verifyEqual(message.c_string, "picked");
            testCase.verifyEmpty(message.c_uint32);
            testCase.verifyEmpty(message.c_nested);
        end

        function defaultMessageIsEmpty(testCase)
            message = demo.alltypes.AllTypes.new();

            bytes = demo.alltypes.AllTypes.encode(message);

            testCase.verifyEmpty(bytes);
            testCase.verifyEqual(demo.alltypes.AllTypes.decode(bytes), message);
            testCase.verifyEqual(demo.alltypes.AllTypes.toJson(message), "{}");
        end

        function negativeZeroIsWritten(testCase)
            % -0 equals 0 but is not the default value; protoc writes it.
            message = struct("f_double", -0, "f_float", single(-0));

            bytes = demo.alltypes.AllTypes.encode(message);
            text = demo.alltypes.AllTypes.toJson(message);

            testCase.verifyEqual(bytes, uint8([9 0 0 0 0 0 0 0 128, 21 0 0 0 128]));
            % -0 would look like an integer, which Python, Java and PHP read as 0.
            testCase.verifyEqual(text, "{""fDouble"":-0.0,""fFloat"":-0.0}");
            testCase.verifyEqual(demo.alltypes.AllTypes.toJson(struct("r_double", [-0; 0; -1.5])), ...
                "{""rDouble"":[-0.0,0,-1.5]}");
            decoded = demo.alltypes.AllTypes.decode(bytes);
            testCase.verifyEqual(1 ./ [decoded.f_double, double(decoded.f_float)], [-Inf, -Inf]);
            fromText = demo.alltypes.AllTypes.fromJson(text);
            testCase.verifyEqual(1 ./ [fromText.f_double, double(fromText.f_float)], [-Inf, -Inf]);
            testCase.verifyEmpty(demo.alltypes.AllTypes.encode(struct("f_double", 0, "f_float", single(0))));
        end

        function encodeAcceptsPartialMessage(testCase)
            partial = struct("f_string", "only this", "r_int32", [1 2 3]);

            decoded = demo.alltypes.AllTypes.decode(demo.alltypes.AllTypes.encode(partial));

            expected = demo.alltypes.AllTypes.new();
            expected.f_string = "only this";
            expected.r_int32 = int32([1; 2; 3]);
            testCase.verifyEqual(decoded, expected);
        end

        function writersRejectArraysInSingularFields(testCase)
            encode = @demo.alltypes.AllTypes.encode;
            toJson = @demo.alltypes.AllTypes.toJson;

            % One tag with two values would be bytes that nothing can read.
            testCase.verifyError(@() encode(struct("f_int32", [1 2])), "protobuf:message:invalidValue");
            testCase.verifyError(@() toJson(struct("f_int32", [1 2])), "protobuf:message:invalidValue");
            testCase.verifyError(@() encode(struct("f_string", ["a", "b"])), "protobuf:message:invalidValue");
            testCase.verifyError(@() toJson(struct("o_bool", [true false])), "protobuf:message:invalidValue");
            % Both writers take text as char and convert a number to the class of the field.
            testCase.verifyEqual(encode(struct("f_string", 'abc')), encode(struct("f_string", "abc")));
            testCase.verifyEqual(toJson(struct("f_string", 'abc')), "{""fString"":""abc""}");
            testCase.verifyEqual(toJson(struct("f_int32", 1.5)), "{""fInt32"":2}");
            testCase.verifyEqual(encode(struct("f_int32", 1.5)), encode(struct("f_int32", 2)));
            % [] in a repeated bytes field is no element.
            testCase.verifyEmpty(encode(struct("r_bytes", [])));
        end

        function writersRejectMissingText(testCase)
            % Protocol buffers have no missing text. An empty cell of a table
            % must not silently become empty text, a field that is left out or
            % the null of JSON, which fromJson rejects in lists and maps.
            none = string(missing);
            cases = {
                "alltypes.AllTypes", "f_string", none
                "alltypes.AllTypes", "f_string", missing
                "alltypes.AllTypes", "f_string", ["" none]
                "alltypes.AllTypes", "o_string", none
                "alltypes.AllTypes", "c_string", none
                "alltypes.AllTypes", "r_string", ["a"; none; "b"]
                "alltypes.AllTypes", "r_string", {'a', none}
                "alltypes.AllTypes", "m_counts", dictionary(none, int32(1))
                "legacy.Legacy", "id", none
                "wellknown.WellKnown", "names", dictionary(int32(1), none)
                "wellknown.WellKnown", "string_value", struct("value", none)
                "wellknown.WellKnown", "value", struct("string_value", none)
                "wellknown.WellKnown", "struct_value", struct("fields", dictionary(none, struct("bool_value", true)))
                "wellknown.WellKnown", "field_mask", struct("paths", ["a"; none])
                "wellknown.WellKnown", "any_item", struct("type_url", none)
                };
            for idxCase = 1:size(cases, 1)
                [className, fieldName, value] = cases{idxCase, :};
                message = struct();
                message.(fieldName) = value;
                for method = ["encode", "toJson"]
                    testCase.verifyError(@() feval("demo." + className + "." + method, message), ...
                        "protobuf:message:invalidValue", "Row " + idxCase + ", " + fieldName + ", " + method);
                end
            end

            % Empty text and a cleared field are no missing text.
            for value = {"", '', [], strings(0, 1)}
                testCase.verifyEmpty(demo.alltypes.AllTypes.encode(struct("f_string", value)));
                testCase.verifyEqual(demo.alltypes.AllTypes.toJson(struct("f_string", value)), "{}");
            end
            testCase.verifyEqual(demo.alltypes.AllTypes.toJson(struct("r_string", ["a"; ""])), "{""rString"":[""a"",""""]}");
        end

        function writersRejectNaNInOtherThanFloats(testCase)
            % MATLAB converts NaN to the integer 0. Written like this, a
            % missing measurement would arrive as a measured zero.
            cases = cell(0, 3);
            for name = ["int32", "int64", "uint32", "uint64", "sint32", "sint64", "fixed32", "fixed64", ...
                    "sfixed32", "sfixed64", "bool", "color"]
                cases = [cases; {
                    "alltypes.AllTypes", "f_" + name, NaN
                    "alltypes.AllTypes", "r_" + name, [1; NaN; 0]
                    }]; %#ok<AGROW> a few rows of a test
            end
            cases = [cases; {
                "alltypes.AllTypes", "f_int32", single(NaN)
                "alltypes.AllTypes", "o_int32", NaN
                "alltypes.AllTypes", "o_bool", NaN
                "alltypes.AllTypes", "c_uint32", NaN
                "alltypes.AllTypes", "c_color", NaN
                "alltypes.AllTypes", "r_unpacked", [1 NaN]
                "alltypes.AllTypes", "m_counts", dictionary(["a" "b"], [1 NaN])
                "alltypes.AllTypes", "f_nested", struct("id", NaN)
                "alltypes.AllTypes", "f_bytes", [1 NaN 3]
                "alltypes.AllTypes", "r_bytes", {{uint8(1), NaN}}
                "alltypes.AllTypes", "r_bytes", [1 NaN]
                "wellknown.WellKnown", "flags", dictionary(true, {[1 NaN]})
                "wellknown.WellKnown", "bytes_value", struct("value", NaN)
                "wellknown.WellKnown", "any_item", struct("value", NaN)
                "wellknown.WellKnown", "any_item", struct("type_url", "x/google.protobuf.Duration", "value", [8 NaN])
                "wellknown.WellKnown", "names", dictionary(NaN, "x")
                "wellknown.WellKnown", "int64_value", struct("value", NaN)
                "wellknown.WellKnown", "bool_value", struct("value", NaN)
                "wellknown.WellKnown", "value", struct("bool_value", NaN)
                "wellknown.WellKnown", "value", struct("null_value", NaN)
                "wellknown.WellKnown", "time", struct("seconds", NaN)
                "wellknown.WellKnown", "time", struct("nanos", NaN)
                "wellknown.WellKnown", "duration", struct("seconds", NaN)
                "wellknown.WellKnown", "duration", struct("nanos", NaN)
                }];
            for idxCase = 1:size(cases, 1)
                [className, fieldName, value] = cases{idxCase, :};
                message = struct(fieldName, value);
                for method = ["encode", "toJson"]
                    testCase.verifyError(@() feval("demo." + className + "." + method, message), ...
                        "protobuf:message:invalidValue", "Row " + idxCase + ", " + fieldName + ", " + method);
                end
            end

            % A floating-point field has the value NaN, a cleared field is not
            % set, and other numbers are still rounded and limited.
            roundTrip = @(message) demo.alltypes.AllTypes.decode(demo.alltypes.AllTypes.encode(message));
            decoded = roundTrip(struct("f_double", NaN, "r_float", [1 NaN], "f_int32", [], "f_bool", [], ...
                "f_int64", 2.7, "f_uint32", -5, "r_sint32", [Inf -Inf]));
            testCase.verifyEqual(decoded.f_double, NaN);
            testCase.verifyEqual(decoded.r_float, single([1; NaN]));
            testCase.verifyEqual(decoded.f_int32, int32(0));
            testCase.verifyEqual(decoded.f_bool, false);
            testCase.verifyEqual(decoded.f_int64, int64(3));
            testCase.verifyEqual(decoded.f_uint32, uint32(0));
            testCase.verifyEqual(decoded.r_sint32, [intmax("int32"); intmin("int32")]);
            testCase.verifyEqual(demo.alltypes.AllTypes.toJson(struct("f_double", NaN, "f_bool", 1)), ...
                "{""fDouble"":""NaN"",""fBool"":true}");
        end

        function jsonShowsMapKeysLikeEncode(testCase)
            % encode converts a key to the type of the schema. JSON must show
            % the same key, else fromJson rejects what toJson wrote.
            className = "demo.wellknown.WellKnown";
            cases = {
                "names", dictionary(2.7, "x"), "3"
                "names", dictionary(-0.4, "x"), "0"
                "names", dictionary(1e10, "x"), "2147483647"
                "names", dictionary(int32(-5), "x"), "-5"
                "ratios", dictionary(1e15, 0.5), "1000000000000000"
                "ratios", dictionary(-1, 0.5), "0"
                "ratios", dictionary(intmax("uint64"), 0.5), "18446744073709551615"
                "flags", dictionary(1, {uint8(7)}), "true"
                "flags", dictionary(false, {uint8(7)}), "false"
                };
            for idxCase = 1:size(cases, 1)
                [name, map, key] = cases{idxCase, :};
                message = struct(name, map);
                text = feval(className + ".toJson", message);
                testCase.verifySubstring(text, "{""" + key + """:", "Row " + idxCase);
                testCase.verifyEqual(feval(className + ".fromJson", text), ...
                    feval(className + ".decode", feval(className + ".encode", message)), "Row " + idxCase);
            end
            % A key that is text already stays as it is.
            testCase.verifyEqual(feval(className + ".toJson", struct("names", dictionary("5", "x"))), ...
                "{""names"":{""5"":""x""}}");
        end

        function negativeZeroIsAnInteger(testCase)
            % A program that rounds a small negative number may write -0.
            fromJson = @demo.alltypes.AllTypes.fromJson;
            for text = ["-0", "-0.0", "-0e3", """-0"""]
                for name = ["Int32", "Int64", "Uint32", "Uint64", "Fixed64", "Sint64"]
                    message = fromJson("{""f" + name + """: " + text + ", ""r" + name + """: [1, " + text + "]}");
                    testCase.verifyEqual(double(message.("f_" + lower(name))), 0, name + ": " + text);
                    testCase.verifyEqual(double(message.("r_" + lower(name))), [1; 0], name + ": " + text);
                end
            end
            for text = ["-1", "-0.5", "-"]
                testCase.verifyError(@() fromJson("{""fUint64"": """ + text + """}"), "protobuf:json:invalidValue", text);
            end
        end

        function encodeRejectsMisspelledField(testCase)
            message = struct("f_strnig", "typo");

            testCase.verifyError(@() demo.alltypes.AllTypes.encode(message), "protobuf:message:unknownField");
        end

        function lastMemberOfOneofWins(testCase)
            % Field 72 (c_string) followed by field 71 (c_uint32).
            bytes = [protogen.runtime.writeScalar(uint8([194 4]), "first", "string"), ...
                protogen.runtime.writeScalar(uint8([184 4]), 9, "uint32")];

            message = demo.alltypes.AllTypes.decode(bytes);

            testCase.verifyEqual(message.c_uint32, uint32(9));
            testCase.verifyEmpty(message.c_string);
        end

        function partsOfMessageFieldAreMerged(testCase)
            % A message field may arrive in several parts, e.g. when two
            % encoded messages are written one after the other. A scalar of a
            % later part replaces that of an earlier one, repeated fields
            % are appended.
            encode = @demo.alltypes.AllTypes.encode;
            first = encode(struct("f_nested", struct("id", 1, "children", struct("id", 10))));
            second = encode(struct("f_nested", struct("label", "x", "children", struct("id", 20))));

            message = demo.alltypes.AllTypes.decode([first, encode(struct("f_int32", 7)), second]);

            testCase.verifyEqual(message.f_nested.id, int32(1));
            testCase.verifyEqual(message.f_nested.label, "x");
            testCase.verifyEqual([message.f_nested.children.id], int32([10 20]));
            testCase.verifyEqual(message.f_int32, int32(7));
            % The same holds for a message that is written as a group: field 7
            % of Legacy with its fields 1 (x) and 2 (y) as doubles.
            id = protogen.runtime.writeScalar(uint8(10), "a", "string");
            group = @(tag, number) [uint8(59), protogen.runtime.writeScalar(uint8(tag), number, "double"), uint8(60)];
            legacy = demo.legacy.Legacy.decode([id, group(9, 1.5), group(17, 2.5)]);
            testCase.verifyEqual([legacy.position.x, legacy.position.y], [1.5, 2.5]);
        end

        function oneofMessageIsMergedUntilOtherMember(testCase)
            encode = @demo.alltypes.AllTypes.encode;
            decode = @demo.alltypes.AllTypes.decode;
            first = encode(struct("c_nested", struct("id", 1)));
            second = encode(struct("c_nested", struct("label", "x")));
            other = encode(struct("c_uint32", 5));

            merged = decode([first, second]);
            replaced = decode([first, other, second]);
            last = decode([first, second, other]);

            testCase.verifyEqual(merged.c_nested.id, int32(1));
            testCase.verifyEqual(merged.c_nested.label, "x");
            % Another member in between clears the message that was there.
            testCase.verifyEqual(replaced.c_nested.id, int32(0));
            testCase.verifyEqual(replaced.c_nested.label, "x");
            testCase.verifyEmpty(replaced.c_uint32);
            testCase.verifyEmpty(last.c_nested);
            testCase.verifyEqual(last.c_uint32, uint32(5));
        end

        function acceptsUnpackedAndPackedMixed(testCase)
            % Field 33 (r_int32): one unpacked value, a packed run, one unpacked value.
            bytes = [protogen.runtime.writeScalar(uint8([136 2]), 1, "int32"), ...
                protogen.runtime.writePacked(uint8([138 2]), [2 3], "int32"), ...
                protogen.runtime.writeScalar(uint8([136 2]), -4, "int32")];

            message = demo.alltypes.AllTypes.decode(bytes);

            testCase.verifyEqual(message.r_int32, int32([1; 2; 3; -4]));
        end

        function keepsUnknownFields(testCase)
            % Field 200 does not exist in the schema.
            unknown = [protogen.runtime.writeScalar(uint8([192 12]), 5, "int32"), ...
                protogen.runtime.writeScalar(uint8([194 12]), "x", "string")];
            known = protogen.runtime.writeScalar(uint8(24), 7, "int32");

            message = demo.alltypes.AllTypes.decode([unknown(1:3), known, unknown(4:end)]);

            testCase.verifyEqual(message.f_int32, int32(7));
            testCase.verifyEqual(message.unknownFields, unknown);
            % Known fields are written first, unknown ones behind them.
            testCase.verifyEqual(demo.alltypes.AllTypes.encode(message), [known, unknown]);
        end

        function fieldWithWrongWireTypeIsUnknown(testCase)
            % Field 3 (f_int32) arrives as number and then as string. The
            % string does not hide the number and is kept as unknown field.
            valid = protogen.runtime.writeScalar(uint8(24), 5, "int32");
            mismatch = protogen.runtime.writeScalar(uint8(26), "text", "string");

            message = demo.alltypes.AllTypes.decode([valid, mismatch]);

            testCase.verifyEqual(message.f_int32, int32(5));
            testCase.verifyEqual(message.unknownFields, mismatch);
            testCase.verifyEqual(demo.alltypes.AllTypes.encode(message), [valid, mismatch]);
            % The same for field 9 of Modern, a closed enum, which arrives as bytes.
            needed = protogen.runtime.writeScalar(uint8(26), "x", "string");
            decoded = demo.modern.Modern.decode([needed, uint8([74 1 65])]);
            testCase.verifyEmpty(decoded.shape);
            testCase.verifyEqual(decoded.unknownFields, uint8([74 1 65]));
        end

        function utf8IsCheckedWhereTheSchemaDemandsIt(testCase)
            % proto3 and the editions verify the UTF-8 of string fields; proto2
            % does not, there the invalid byte becomes the replacement character.
            invalid = uint8(255);
            proto3 = protogen.runtime.writeDelimited(uint8(114), invalid);
            proto3Repeated = protogen.runtime.writeDelimited(uint8([226 2]), invalid);
            edition = protogen.runtime.writeDelimited(uint8(26), invalid);
            proto2 = [uint8([8 1]), protogen.runtime.writeDelimited(uint8(18), invalid)];

            testCase.verifyError(@() demo.alltypes.AllTypes.decode(proto3), "protobuf:wire:malformed");
            testCase.verifyError(@() demo.alltypes.AllTypes.decode(proto3Repeated), "protobuf:wire:malformed");
            testCase.verifyError(@() demo.modern.Modern.decode(edition), "protobuf:wire:malformed");
            testCase.verifyEqual(demo.presence.Texts.decode(proto2).label, string(char(65533)));
        end

        function truncatedMessageIsRejected(testCase)
            bytes = testCase.referenceBytes("alltypes");

            testCase.verifyError(@() demo.alltypes.AllTypes.decode(bytes(1:end - 1)), "protobuf:wire:malformed");
        end

        function nestingOfMessagesIsLimited(testCase)
            % The innermost of 101 messages is embedded in 100 others, the
            % limit of other implementations; one more level is rejected.
            allowed = demo.alltypes.AllTypes.Nested.encode(GeneratorTest.nestedMessages(101));
            tooDeep = demo.alltypes.AllTypes.Nested.encode(GeneratorTest.nestedMessages(102));

            testCase.verifyEqual(demo.alltypes.AllTypes.Nested.decode(allowed), GeneratorTest.nestedMessages(101));
            testCase.verifyError(@() demo.alltypes.AllTypes.Nested.decode(tooDeep), "protobuf:wire:malformed");
            % A singular message field counts like a repeated one.
            outer = demo.alltypes.AllTypes.new();
            outer.f_nested = GeneratorTest.nestedMessages(101);
            testCase.verifyError(@() demo.alltypes.AllTypes.decode(demo.alltypes.AllTypes.encode(outer)), ...
                "protobuf:wire:malformed");
        end

        function mutatedInputIsReadOrRejected(testCase, Reference) %#ok<naming.variable.casing> must match the name of the TestParameter property
            % Fuzzing: the reference message, changed at random places, as
            % bytes and as JSON. Whatever arrives is read or rejected with an
            % error of the runtime, and what was read is written consistently,
            % see fuzz.checkInput. The seed is fixed, so that a failure can be
            % repeated. PROTOGEN_FUZZ_ROUNDS sets the number of inputs,
            % PROTOGEN_FUZZ_SEED another seed.
            testCase.assumeGenerated(Reference.Class);
            original = testCase.referenceBytes(Reference.File);
            % char, because the text is cut and joined at positions.
            text = char(testCase.referenceJson(Reference.File));
            seed = testCase.fuzzSetting("PROTOGEN_FUZZ_SEED", 1);
            stream = RandStream("mt19937ar", Seed=seed);
            nRounds = testCase.fuzzSetting("PROTOGEN_FUZZ_ROUNDS", 15);
            for idxRound = 1:nRounds
                bytes = fuzz.mutateBytes(original, stream);
                testCase.assertEqual(fuzz.checkInput(Reference.Class, bytes), "", ...
                    "Seed " + seed + ", round " + idxRound + ", bytes " + mat2str(bytes));
                mutated = fuzz.mutateText(text, stream);
                % Every second text is read with unknown names ignored.
                testCase.assertEqual(fuzz.checkInput(Reference.Class, mutated, mod(idxRound, 2) == 0), "", ...
                    "Seed " + seed + ", round " + idxRound + ", JSON " + mutated);
            end
        end

        function randomMessagesSurviveRoundTrip(testCase, FuzzClass) %#ok<naming.variable.casing> must match the name of the TestParameter property
            % Fuzzing: valid messages with values at the limits of their
            % types must pass the binary encoding and JSON unchanged, see
            % fuzz.randomMessage and fuzz.checkRoundTrip.
            testCase.assumeGenerated(FuzzClass);
            seed = testCase.fuzzSetting("PROTOGEN_FUZZ_SEED", 1);
            stream = RandStream("mt19937ar", Seed=seed);
            nRounds = testCase.fuzzSetting("PROTOGEN_FUZZ_ROUNDS", 25);
            nValid = 0;
            for idxRound = 1:nRounds
                message = fuzz.randomMessage(FuzzClass, stream);
                problem = fuzz.checkRoundTrip(FuzzClass, message);
                % A message without one of its required fields is none.
                if problem ~= "invalid"
                    nValid = nValid + 1;
                    testCase.assertEqual(problem, "", ...
                        "Seed " + seed + ", round " + idxRound + " of " + FuzzClass + ".");
                end
            end
            testCase.verifyGreaterThan(nValid, 0, "No random message was valid.");
        end

        function enumValuesUseTheirJsonNames(testCase)
            testCase.assumeGenerated("demo.enumnames.Report");
            toJson = @demo.enumnames.Report.toJson;
            escaped = "say ""hi""" + newline + char(228);
            message = demo.enumnames.Report.new();
            message.state = 1;
            message.states = int32((0:6)');
            message.by_name = dictionary("a", int32(5));
            message.single = 7;
            message.singles = int32([7; 8]);

            text = toJson(message);

            % A number without name stays a number, the name "4" is a text.
            testCase.verifyEqual(text, "{""state"":""active"",""states"":[""STATE_UNKNOWN"",""active"","""",""say \""hi\""\n" ...
                + char(228) + """,""4"",""done"",6],""byName"":{""a"":""done""},""single"":""only"",""singles"":[""only"",""SINGLE_PLAIN""]}");
            testCase.verifyEqual(demo.enumnames.Report.fromJson(text).states, message.states);
            testCase.verifyEqual(toJson(demo.enumnames.Report.fromJson(text)), text);
            % The class of the enum itself keeps the declared names.
            testCase.verifyEqual(demo.enumnames.State.toName(int32(1)), "STATE_ACTIVE");
            testCase.verifyError(@() demo.enumnames.State.fromName("active"), "protobuf:enum:unknownName");
            jsonNames = demo.enumnames.State.jsonNames();
            testCase.verifyEqual(jsonNames(["STATE_ACTIVE", "STATE_EMPTY", "STATE_ESCAPED", "STATE_FINISHED"]), ...
                ["active", "", escaped, "done"]);
            testCase.verifyFalse(isKey(jsonNames, "STATE_UNKNOWN"));
            testCase.verifyEqual(numEntries(demo.alltypes.Color.jsonNames()), 0);
        end

        function enumValuesAreReadByBothNames(testCase)
            testCase.assumeGenerated("demo.enumnames.Report");
            fromJson = @demo.enumnames.Report.fromJson;

            message = fromJson("{""states"": [""active"", ""STATE_ACTIVE"", 1, """", ""4"", 4, ""done"", ""STATE_FINISHED""]," ...
                + """byName"": {""a"": ""active"", ""b"": ""STATE_DONE""}, ""singles"": [""only"", ""SINGLE_ONLY"", 7]}");

            testCase.verifyEqual(message.states, int32([1; 1; 1; 2; 4; 4; 5; 5]));
            testCase.verifyEqual(message.by_name(["a", "b"]), int32([1 5]));
            testCase.verifyEqual(message.singles, int32([7; 7; 7]));
            % Names are told apart by case, and an unknown one is still unknown.
            testCase.verifyError(@() fromJson("{""state"": ""Active""}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""single"": """"}"), "protobuf:json:invalidValue");
            ignored = fromJson("{""state"": ""nope"", ""states"": [""nope"", ""active""]}", IgnoreUnknownFields=true);
            testCase.verifyEmpty(ignored.state);
            testCase.verifyEqual(ignored.states, int32(1));
        end

        function runtimeAcceptsEnumClassWithoutJsonNames(testCase)
            % A class of version 1.0 lacks the method jsonNames. It may share
            % the namespace of the runtime functions with newer classes.
            testCase.verifyEqual(numEntries(demo.runtime.enumJsonNames("demo.alltypes.AllTypes")), 0);
        end

        function enumClassConvertsNames(testCase)
            testCase.verifyEqual(demo.alltypes.Color.toName(int32([5 0 77])), ...
                ["COLOR_BLUE", "COLOR_UNSPECIFIED", "77"]);
            testCase.verifyEqual(demo.alltypes.Color.fromName(["COLOR_RED"; "77"]), int32([1; 77]));
            testCase.verifyEqual(demo.alltypes.AllTypes.Mode.fromName("MODE_SLOW"), int32(-1));
            numbers = demo.alltypes.Color.values();
            testCase.verifyEqual(numbers("COLOR_BLUE"), int32(5));
            testCase.verifyError(@() demo.alltypes.Color.fromName("COLOR_PINK"), "protobuf:enum:unknownName");
            % Only the plain text of an int32 number counts as number.
            testCase.verifyEqual(demo.alltypes.Color.fromName("-2147483648"), intmin("int32"));
            for name = ["inf", "1e3", " 5", "i", "1.0", "2147483648"]
                testCase.verifyError(@() demo.alltypes.Color.fromName(name), "protobuf:enum:unknownName", ...
                    name + " was accepted.");
            end
            % The error names the text that is unknown, not the first one.
            try
                demo.alltypes.Color.fromName(["7", "BOGUS"]);
            catch exception
                testCase.verifySubstring(exception.message, "BOGUS");
            end
            testCase.verifyError(@() demo.alltypes.AllTypes.fromJson("{""fColor"": ""1e10""}"), ...
                "protobuf:json:invalidValue");
        end

        function mapsAreDictionaries(testCase)
            message = demo.wellknown.WellKnown.decode(testCase.referenceBytes("wellknown"));

            testCase.verifyEqual(message.names(int32(-3)), "minus");
            testCase.verifyEqual(message.items("first").amount, int64(1));
            testCase.verifyEqual(message.items("second").name, "");
            testCase.verifyEqual(message.flags(true), {uint8(1)});
            testCase.verifyEqual(message.ratios(intmax("uint64")), 0.25);
            fresh = demo.wellknown.WellKnown.new();
            fresh.names(5) = "five";
            decoded = demo.wellknown.WellKnown.decode(demo.wellknown.WellKnown.encode(fresh));
            testCase.verifyEqual(keys(decoded.names), int32(5));
        end

        function proto2GroupsAndRequiredFields(testCase)
            message = demo.legacy.Legacy.decode(testCase.referenceBytes("legacy"));

            testCase.verifyEqual(message.position.x, 1.5);
            testCase.verifyEqual([message.step.name], "one");
            testCase.verifyEmpty(message.step(2).name);
            testCase.verifyEqual(message.child.position.x, 0);
            % An optional proto2 field is set although it holds zero.
            testCase.verifyEqual(message.count, int32(0));
            testCase.verifyEmpty(demo.legacy.Legacy.new().count);
            testCase.verifyError(@() demo.legacy.Legacy.encode(struct("count", 1)), ...
                "protobuf:message:missingRequired");
            testCase.verifyError(@() demo.legacy.Legacy.decode(uint8([16 1])), ...
                "protobuf:message:missingRequired");
        end

        function proto2ExtensionSurvivesAsUnknownField(testCase)
            bytes = testCase.referenceBytes("legacy");

            message = demo.legacy.Legacy.decode(bytes);

            % Field 100 with the text "extended".
            testCase.verifyEqual(message.unknownFields, [uint8([162 6 8]), uint8('extended')]);
        end

        function closedEnumKeepsUnnamedNumbersAsUnknown(testCase)
            % The message was written with a newer schema that has more enum
            % values and fields.
            bytes = testCase.referenceBytes("newer");
            original = demo.legacy.NewerLegacy.decode(bytes);

            older = demo.legacy.Legacy.decode(bytes);
            restored = demo.legacy.NewerLegacy.decode(demo.legacy.Legacy.encode(older));

            testCase.verifyEmpty(older.level);
            testCase.verifyEmpty(older.picked);
            testCase.verifyEqual(older.levels, int32([1; 2]));
            testCase.verifyEqual(restored.level, original.level);
            testCase.verifyEqual(restored.picked, original.picked);
            testCase.verifyEqual(sort(restored.levels), sort(original.levels));
            testCase.verifyEqual(restored.added, "more");
            testCase.verifyEqual(restored.extra.value, int32(9));
        end

        function unnamedNumberDoesNotHideClosedEnum(testCase)
            % LEVEL_LOW is 1; the closed enum does not name 98 and 99. protoc
            % reads the same from these bytes: the last named number counts,
            % wherever the others stand, and all the others are unknown.
            required = uint8([10 1 97]);
            low = uint8([24 1]);
            high = uint8([24 2]);
            unnamed = uint8([24 99]);
            other = uint8([24 98]);
            decode = @demo.legacy.Legacy.decode;

            before = decode([required, unnamed, low]);
            behind = decode([required, low, unnamed]);
            among = decode([required, unnamed, low, other, high, unnamed]);
            alone = decode([required, other, unnamed]);

            testCase.verifyEqual(before.level, int32(1));
            testCase.verifyEqual(before.unknownFields, unnamed);
            testCase.verifyEqual(behind, before);
            testCase.verifyEqual(among.level, int32(2));
            testCase.verifyEqual(among.unknownFields, [unnamed, other, unnamed]);
            testCase.verifyEmpty(alone.level);
            testCase.verifyEqual(alone.unknownFields, [other, unnamed]);
        end

        function unnamedNumberDoesNotSelectOneofMember(testCase)
            % A number that the closed enum does not name is an unknown field,
            % so it leaves the oneof as it is. protoc reads the same.
            required = uint8([10 1 97]);
            text = uint8([82 1 120]);
            low = uint8([88 1]);
            unnamed = uint8([88 99]);
            decode = @demo.legacy.Legacy.decode;

            for bytes = {[text, unnamed], [unnamed, text], [low, unnamed, text]}
                message = decode([required, bytes{1}]);
                testCase.verifyEqual(message.text, "x");
                testCase.verifyEmpty(message.picked);
                testCase.verifyEqual(message.unknownFields, unnamed);
            end
            for bytes = {[low, unnamed], [unnamed, low], [text, low, unnamed]}
                message = decode([required, bytes{1}]);
                testCase.verifyEqual(message.picked, int32(1));
                testCase.verifyEmpty(message.text);
                testCase.verifyEqual(message.unknownFields, unnamed);
            end

            % Between two parts of a message, it does not separate them, but a
            % named number does.
            first = uint8([10 2 8 5]);
            second = uint8([10 2 16 6]);
            merged = demo.legacy.Selection.decode([first, uint8([16 99]), second]);
            replaced = demo.legacy.Selection.decode([first, uint8([16 1]), second]);
            testCase.verifyEqual(merged.part.first, int32(5));
            testCase.verifyEqual(merged.part.second, int32(6));
            testCase.verifyEqual(merged.unknownFields, uint8([16 99]));
            testCase.verifyEmpty(replaced.part.first);
            testCase.verifyEqual(replaced.part.second, int32(6));
        end

        function fieldSetBesideUnnamedNumberSurvives(testCase)
            % A message of a newer schema is read, changed and written again.
            % encode writes the unknown fields last, behind the new value.
            received = demo.legacy.Legacy.decode(uint8([10 1 97, 24 99, 88 99]));
            received.level = int32(1);
            received.text = "hello";

            message = demo.legacy.Legacy.decode(demo.legacy.Legacy.encode(received));

            testCase.verifyEqual(message, received);
        end

        function editionFeaturesDecidePresenceAndEncoding(testCase)
            fresh = demo.modern.Modern.new();
            message = demo.modern.Modern.decode(testCase.referenceBytes("modern"));

            testCase.verifyEmpty(fresh.explicit);
            testCase.verifyEqual(fresh.implicit, int32(0));
            testCase.verifyEqual(message.explicit, int32(0));
            testCase.verifyEqual(message.delimited.label, "d");
            testCase.verifyEqual([message.parts.size]', int32([1; 0]));
            testCase.verifyError(@() demo.modern.Modern.encode(fresh), "protobuf:message:missingRequired");
            % A closed enum of the edition file keeps unnamed numbers out of the field.
            bytes = [protogen.runtime.writeScalar(uint8(26), "x", "string"), ...
                protogen.runtime.writeScalar(uint8(72), 7, "enum"), protogen.runtime.writeScalar(uint8(80), 7, "enum")];
            decoded = demo.modern.Modern.decode(bytes);
            testCase.verifyEmpty(decoded.shape);
            testCase.verifyEqual(decoded.open_shape, int32(7));
            testCase.verifyEqual(decoded.unknownFields, uint8([72 7]));
        end

        function emptyBytesCountAsSet(testCase)
            % protoc wrote these bytes for data: "" extra: "" chosen: "". A
            % bytes field with presence is not set if it is [], and set to
            % the empty value if it is an empty uint8 array.
            bytes = uint8([10 0 18 0 26 0]);

            message = demo.presence.Blobs.decode(bytes);
            text = demo.presence.Blobs.toJson(message);

            testCase.verifyEqual(message.extra, zeros(1, 0, "uint8"));
            testCase.verifyEqual(demo.presence.Blobs.encode(message), bytes);
            testCase.verifyEqual(text, "{""data"":"""",""extra"":"""",""chosen"":""""}");
            testCase.verifyEqual(demo.presence.Blobs.fromJson(text), message);
            testCase.verifyEqual(demo.presence.Blobs.encode(struct("data", uint8(1))), uint8([10 1 1]));
            testCase.verifyError(@() demo.presence.Blobs.encode(struct("extra", uint8(1))), ...
                "protobuf:message:missingRequired");
        end

        function mapEntriesAreNeverGroups(testCase)
            % The file sets message_encoding = DELIMITED. protoc wrote these
            % bytes for parts { key: "k" value { amount: 1 } } direct { amount: 2 }:
            % the value of the entry has a length prefix, the field direct is a group.
            bytes = uint8([10 7 10 1 107 18 2 8 1, 19 8 2 20]);

            message = demo.maps.Maps.decode(bytes);

            testCase.verifyEqual(message.parts("k").amount, int32(1));
            testCase.verifyEqual(message.direct.amount, int32(2));
            testCase.verifyEqual(demo.maps.Maps.encode(message), bytes);
        end

        function mapEntriesMayOmitKeyAndValue(testCase)
            % The entries of counts: "a" without value, "b" with 5 and one
            % without key that holds 7. The explicit presence of the edition
            % does not apply to them; what is missing has its default.
            bytes = uint8([26 3 10 1 97, 26 5 10 1 98 16 5, 26 2 16 7]);

            message = demo.maps.Maps.decode(bytes);

            testCase.verifyEqual(message.counts(["a"; "b"; ""]), int32([0; 5; 7]));
        end

        function mapOfClosedEnumKeepsUnnamedAsUnknown(testCase)
            % The entries of levels: "z" with 9, which the closed enum does
            % not name, and "y" with LEVEL_LOW. protoc keeps the entry of "z"
            % as a whole in the unknown fields of the message.
            unnamed = uint8([34 5 10 1 122 16 9]);
            named = uint8([34 5 10 1 121 16 1]);

            message = demo.maps.Maps.decode([unnamed, named]);

            testCase.verifyEqual(keys(message.levels), "y");
            testCase.verifyEqual(message.levels("y"), int32(1));
            testCase.verifyEqual(message.unknownFields, unnamed);
            testCase.verifyEqual(demo.maps.Maps.encode(message), [named, unnamed]);
        end

        function closedEnumRejectsUnnamedNumbersInJson(testCase)
            % decode keeps a number that a closed enum does not name as
            % unknown field. JSON has no such place, so fromJson rejects it.
            fromJson = @demo.legacy.Legacy.fromJson;

            named = fromJson("{""id"": ""x"", ""level"": 2, ""levels"": [1, ""2"", ""LEVEL_LOW""]}");

            testCase.verifyEqual(named.level, int32(2));
            testCase.verifyEqual(named.levels, int32([1; 2; 1]));
            testCase.verifyError(@() fromJson("{""id"": ""x"", ""level"": 9}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""id"": ""x"", ""level"": ""9""}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""id"": ""x"", ""levels"": [1, 9]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""id"": ""x"", ""levels"": [""LEVEL_LOW"", 9]}"), ...
                "protobuf:json:invalidValue");
            testCase.verifyError(@() demo.maps.Maps.fromJson("{""levels"": {""z"": 9}}"), "protobuf:json:invalidValue");
            % An open enum keeps the number.
            testCase.verifyEqual(demo.alltypes.AllTypes.fromJson("{""fColor"": 77}").f_color, int32(77));
            % IgnoreUnknownFields leaves the number out, like an unknown name.
            ignored = fromJson("{""id"": ""x"", ""level"": 9, ""levels"": [1, 9, 2]}", IgnoreUnknownFields=true);
            testCase.verifyEmpty(ignored.level);
            testCase.verifyEqual(ignored.levels, int32([1; 2]));
            testCase.verifyEmpty(fromJson("{""id"": ""x"", ""levels"": [9]}", IgnoreUnknownFields=true).levels);
            map = demo.maps.Maps.fromJson("{""levels"": {""z"": 9, ""y"": ""LEVEL_LOW""}}", IgnoreUnknownFields=true);
            testCase.verifyEqual(keys(map.levels), "y");
        end

        function newerEditionGeneratesSameCode(testCase, NewerEdition) %#ok<naming.variable.casing> must match the name of the TestParameter property
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % The editions 2024 and 2026 did not change the features that
            % decide about the encoding. The schema of modern.proto, marked
            % as one of these editions, must therefore yield the same code.
            % The edition is changed in the descriptor set, so that the test
            % does not depend on a protoc that knows the newer editions.
            outputFolder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            descriptorFile = testCase.modernDescriptorSet(outputFolder, NewerEdition);

            protogen.generate(DescriptorSet=descriptorFile, OutputFolder=outputFolder, ...
                RuntimeNamespace="demo.runtime");

            generated = fullfile(outputFolder, "+demo", "+modern", "Modern.m");
            testCase.verifyEqual(readlines(generated), readlines(which("demo.modern.Modern")));
        end

        function unknownEditionIsRejected(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            outputFolder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            % 9999 is EDITION_UNSTABLE, whose defaults may change at any time.
            descriptorFile = testCase.modernDescriptorSet(outputFolder, 9999);

            generate = @() protogen.generate(DescriptorSet=descriptorFile, OutputFolder=outputFolder);

            testCase.verifyError(generate, "protogen:generate:unsupported");
            % 1500 is a number that google.protobuf.Edition does not name. The
            % descriptor classes keep it among the unknown fields, where the
            % generator must still find it to name it in the error.
            testCase.modernDescriptorSet(outputFolder, 1500);
            testCase.verifyError(generate, "protogen:generate:unsupported");
            testCase.verifySubstring(testCase.errorMessage(generate), "1500");
        end

        function wellKnownTypesHaveTheirJsonForm(testCase)
            message = demo.wellknown.WellKnown.new();
            message.time = struct("seconds", 1700000000, "nanos", 120000000);
            message.duration_negative = struct("seconds", -1, "nanos", -500000000);
            message.int64_value = struct("value", intmin("int64"));
            message.field_mask = struct("paths", ["user.display_name"; "photo"]);
            message.value = struct("bool_value", true);
            message.any_duration = struct("type_url", "type.googleapis.com/google.protobuf.Duration", ...
                "value", google.protobuf.Duration.encode(struct("seconds", 2)));

            text = demo.wellknown.WellKnown.toJson(message);

            testCase.verifyEqual(text, "{""time"":""2023-11-14T22:13:20.120Z""," ...
                + """durationNegative"":""-1.500s"",""int64Value"":""-9223372036854775808""," ...
                + """value"":true,""fieldMask"":""user.displayName,photo""," ...
                + """anyDuration"":{""@type"":""type.googleapis.com/google.protobuf.Duration"",""value"":""2s""}}");
        end

        function emptyWellKnownTypesHaveAJsonForm(testCase)
            message = demo.wellknown.WellKnown.new();
            message.struct_value = google.protobuf.Struct.new();
            message.list_value = google.protobuf.ListValue.new();
            message.field_mask = google.protobuf.FieldMask.new();
            message.any_item = google.protobuf.Any.new();

            text = demo.wellknown.WellKnown.toJson(message);

            testCase.verifyEqual(text, "{""structValue"":{},""listValue"":[],""fieldMask"":"""",""anyItem"":{}}");
            testCase.verifyEqual(demo.wellknown.WellKnown.encode(demo.wellknown.WellKnown.fromJson(text)), ...
                demo.wellknown.WellKnown.encode(message));
        end

        function wellKnownTypesAreCheckedWhenWritten(testCase)
            toJson = @demo.wellknown.WellKnown.toJson;
            message = demo.wellknown.WellKnown.new();
            % Values without a JSON form: times outside of the years 0001 to
            % 9999, nanoseconds beyond a second, durations of more than 10000
            % years or with two signs, numbers that are not finite, and a
            % packed message whose type the Any does not name.
            invalid = {
                "time", struct("seconds", 253402300800)
                "time", struct("seconds", -62135596801)
                "time", struct("nanos", -1)
                "time", struct("nanos", 1000000000)
                "duration", struct("seconds", 315576000001)
                "duration", struct("seconds", 1, "nanos", -1)
                "duration", struct("nanos", 1000000000)
                "value", struct("number_value", NaN)
                "value", struct("number_value", -Inf)
                "any_item", struct("value", uint8([8 1]))
                };

            for idxCase = 1:size(invalid, 1)
                broken = message;
                broken.(invalid{idxCase, 1}) = invalid{idxCase, 2};
                testCase.verifyError(@() toJson(broken), "protobuf:json:invalidValue", ...
                    jsonencode(invalid{idxCase, 2}) + " was written as " + invalid{idxCase, 1} + ".");
            end
            message.any_item = struct("type_url", "type.googleapis.com/demo.Missing");
            testCase.verifyError(@() toJson(message), "protobuf:json:unknownType");
        end

        function jsonShowsWellKnownTypesLikeEncode(testCase)
            toJson = @demo.wellknown.WellKnown.toJson;
            encode = @demo.wellknown.WellKnown.encode;
            % encode rounds a number to the integer of the field and takes []
            % as the default value. JSON must show the same message.
            % posixtime(datetime("now")) is no whole number, for example.
            written = {
                "time", struct("seconds", 1700000000.7), """2023-11-14T22:13:21Z"""
                "time", struct("seconds", single(2.5), "nanos", 0.4), """1970-01-01T00:00:03Z"""
                "time", struct("seconds", [], "nanos", []), """1970-01-01T00:00:00Z"""
                "time", struct("nanos", 1.5e6), """1970-01-01T00:00:00.001500Z"""
                "duration", struct("seconds", 1.5), """2s"""
                "duration", struct("seconds", -0.4), """0s"""
                "duration", struct("seconds", -0.4, "nanos", 5), """0.000000005s"""
                "duration", struct("seconds", 253402300799.4), """253402300799s"""
                "duration", struct("seconds", [], "nanos", -0.4), """0s"""
                "double_value", struct("value", []), "0"
                "int64_value", struct("value", []), """0"""
                "bool_value", struct("value", []), "false"
                "string_value", struct("value", []), """"""
                "bytes_value", struct("value", []), """"""
                "any_item", struct("type_url", []), "{}"
                };
            for idxCase = 1:size(written, 1)
                [name, value, expected] = written{idxCase, :};
                message = struct(name, value);
                text = toJson(message);
                testCase.verifyEqual(extractAfter(text, ":"), expected + "}", "Row " + idxCase + ", " + name);
                testCase.verifyEqual(toJson(demo.wellknown.WellKnown.decode(encode(message))), text, ...
                    "Row " + idxCase + ", " + name + ", differs from the bytes.");
            end

            % An array is no value of a singular field.
            rejected = {
                "time", struct("seconds", [1 2])
                "duration", struct("nanos", [1 2])
                "double_value", struct("value", [1 2 3])
                "string_value", struct("value", ["a" "b"])
                "value", struct("number_value", [1 2])
                "value", struct("string_value", ["a" "b"])
                "value", struct("bool_value", [true false])
                "value", struct("null_value", [0 0])
                "any_item", struct("type_url", ["a" "b"])
                };
            for idxCase = 1:size(rejected, 1)
                message = struct(rejected{idxCase, 1}, rejected{idxCase, 2});
                testCase.verifyError(@() toJson(message), "protobuf:message:invalidValue", "Row " + idxCase);
                testCase.verifyError(@() encode(message), "protobuf:message:invalidValue", "Row " + idxCase);
            end
        end

        function nestingOfAnyIsLimitedInJson(testCase)
            % decode does not look into the bytes of an Any, so only toJson
            % sees how deeply Any are nested in each other.
            toJson = @google.protobuf.Any.toJson;

            testCase.verifyEqual(count(toJson(nestedAny(200)), "@type"), 199);
            testCase.verifyError(@() toJson(nestedAny(201)), "protobuf:json:invalidValue");
            testCase.verifyError(@() toJson(nestedAny(2000)), "protobuf:json:invalidValue");

            function message = nestedAny(nLevels)
                % Chain of nLevels messages of the type Any; the innermost holds nothing.
                message = google.protobuf.Any.new();
                for idxLevel = 2:nLevels
                    outer = google.protobuf.Any.new();
                    outer.type_url = "type.googleapis.com/google.protobuf.Any";
                    outer.value = google.protobuf.Any.encode(message);
                    message = outer;
                end
            end
        end

        function wellKnownTypesRejectOtherKindsOfJson(testCase)
            fromJson = @demo.wellknown.WellKnown.fromJson;
            duration = "type.googleapis.com/google.protobuf.Duration";
            % Every type has one JSON form. An Any needs "@type" as text, and
            % "value" if the packed type has a form of its own.
            texts = ["{""time"": 1}", "{""duration"": 1}", "{""structValue"": [1]}", "{""listValue"": {}}", ...
                "{""fieldMask"": 1}", "{""anyItem"": 1}", "{""anyItem"": {""name"": ""x""}}", ...
                "{""anyItem"": {""@type"": 1}}", "{""anyDuration"": {""@type"": """ + duration + """}}"];

            for text = texts
                testCase.verifyError(@() fromJson(text), "protobuf:json:invalidValue", text + " was accepted.");
            end
            % An empty object is an Any that holds nothing.
            testCase.verifyEqual(fromJson("{""anyItem"": {}}").any_item, google.protobuf.Any.new());
        end

        function membersOfAnyAreChecked(testCase)
            fromJson = @(members, varargin) demo.wellknown.WellKnown.fromJson("{""anyItem"": {" + members + "}}", varargin{:});
            type = """@type"": ""type.googleapis.com/google.protobuf.Duration""";
            other = """@type"": ""type.googleapis.com/google.protobuf.Empty""";
            value = """value"": ""1s""";
            expected = fromJson(type + "," + value);

            % A misspelled member must not vanish, as in any other message.
            withUnknown = type + "," + value + ", ""foo"": 7";
            testCase.verifyError(@() fromJson(withUnknown), "protobuf:json:unknownField");
            testCase.verifyEqual(fromJson(withUnknown, IgnoreUnknownFields=true), expected);
            % Of two members with one name, none is the right one.
            for members = [type + "," + type + "," + value, type + "," + other + "," + value, ...
                    type + "," + value + "," + value, type + "," + value + ", ""value"": ""2s"""]
                testCase.verifyError(@() fromJson(members), "protobuf:json:invalidValue", members);
                testCase.verifyError(@() fromJson(members, IgnoreUnknownFields=true), "protobuf:json:invalidValue", members);
            end
        end

        function fieldMaskMustReadBackUnchanged(testCase)
            % fooBar would be written as fooBar and read back as foo_bar.
            message = demo.wellknown.WellKnown.new();
            for path = ["fooBar", "foo__bar", "foo_3"]
                message.field_mask = struct("paths", path);
                testCase.verifyError(@() demo.wellknown.WellKnown.toJson(message), "protobuf:json:invalidValue", ...
                    path + " was written.");
            end
            testCase.verifyError(@() demo.wellknown.WellKnown.fromJson("{""fieldMask"": ""foo_bar""}"), ...
                "protobuf:json:invalidValue");
        end

        function readsTimestampWithOffset(testCase)
            text = "{""time"": ""2023-11-14T23:13:20.5+01:00""}";

            message = demo.wellknown.WellKnown.fromJson(text);

            testCase.verifyEqual(message.time.seconds, int64(1700000000));
            testCase.verifyEqual(message.time.nanos, int32(500000000));
        end

        function timestampAndDurationAreValidated(testCase)
            % What fromJson reads, toJson must be able to write: dates that
            % exist, in the years 0001 to 9999, and durations of up to 10000 years.
            fromJson = @(name, text) demo.wellknown.WellKnown.fromJson("{""" + name + """: """ + text + """}");
            invalidTimes = ["2023-13-01T00:00:00Z", "2023-02-29T00:00:00Z", "2023-01-00T00:00:00Z", ...
                "2023-01-01T24:00:00Z", "2023-01-01T00:60:00Z", "2023-01-01T00:00:60Z", "0000-01-01T00:00:00Z", ...
                "2023-11-14t22:13:20Z", "2023-11-14T22:13:20z", "9999-12-31T23:59:59-01:00", ...
                "2023-01-01T00:00:00+24:00"];

            for text = invalidTimes
                testCase.verifyError(@() fromJson("time", text), "protobuf:json:invalidValue", text + " was accepted.");
            end
            testCase.verifyEqual(fromJson("time", "2024-02-29T23:59:59Z").time.seconds, int64(1709251199));
            testCase.verifyEqual(fromJson("time", "0001-01-01T00:00:00Z").time.seconds, int64(-62135596800));
            testCase.verifyEqual(fromJson("time", "9999-12-31T23:59:59Z").time.seconds, int64(253402300799));
            testCase.verifyError(@() fromJson("duration", "315576000001s"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("duration", "-315576000001s"), "protobuf:json:invalidValue");
            testCase.verifyEqual(fromJson("duration", "-315576000000.5s").duration.seconds, int64(-315576000000));
        end

        function anyOfUnknownTypeIsRejected(testCase)
            text = "{""anyItem"": {""@type"": ""type.googleapis.com/demo.Missing"", ""x"": 1}}";

            testCase.verifyError(@() demo.wellknown.WellKnown.fromJson(text), "protobuf:json:unknownType");
        end

        function jsonAcceptsAlternativeNotations(testCase)
            text = "{""f_int64"": 5, ""fInt32"": ""-7"", ""f_color"": 5, ""fDouble"": ""NaN"", " ...
                + """rInt64"": [1, 9223372036854775807], ""fUint64"": 1e3, ""fBytes"": ""AAH_"", " ...
                + """fNested"": null, ""rFloat"": [""Infinity"", 2.5]}";

            message = demo.alltypes.AllTypes.fromJson(text);

            testCase.verifyEqual(message.f_int64, int64(5));
            testCase.verifyEqual(message.f_int32, int32(-7));
            testCase.verifyEqual(message.f_color, int32(5));
            testCase.verifyEqual(message.f_double, NaN);
            testCase.verifyEqual(message.r_int64, [int64(1); intmax("int64")]);
            testCase.verifyEqual(message.f_uint64, uint64(1000));
            testCase.verifyEqual(message.f_bytes, uint8([0 1 255]));
            testCase.verifyEmpty(message.f_nested);
            testCase.verifyEqual(message.r_float, single([Inf; 2.5]));
            % Integers in exponent notation keep all digits of 64 bits.
            large = demo.alltypes.AllTypes.fromJson("{""fUint64"": 1e19, ""fInt64"": ""9.223372036854775807e18"", " ...
                + """fInt32"": 2.50e1, ""fSint64"": -0.0}");
            testCase.verifyEqual(large.f_uint64, uint64(10000000000000000000));
            testCase.verifyEqual(large.f_int64, intmax("int64"));
            testCase.verifyEqual(large.f_int32, int32(25));
            testCase.verifyEqual(large.f_sint64, int64(0));
        end

        function jsonRejectsInvalidInput(testCase)
            fromJson = @demo.alltypes.AllTypes.fromJson;

            testCase.verifyError(@() fromJson("{""nope"": 1}"), "protobuf:json:unknownField");
            testCase.verifyError(@() fromJson("{""fInt32"": 1.5}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fInt32"": 4294967296}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fUint32"": -1}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fBool"": 1}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fColor"": ""COLOR_PINK""}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""rInt64"": [1, 9223372036854775808]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""rUint64"": [-5]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""rInt32"": [""1"", ""2x""]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""rInt64"": ["" 7""]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""rFloat"": [1e40]}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""cString"": ""a"", ""cUint32"": 1}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fInt32"": 1"), "protobuf:json:malformed");
            testCase.verifyError(@() fromJson("{""fInt32"": 1} x"), "protobuf:json:malformed");
            testCase.verifyError(@() fromJson("{""rDouble"": [1,]}"), "protobuf:json:malformed");
            % Padding inside base64 text, an invalid escape and a raw tab in a string.
            testCase.verifyError(@() fromJson("{""fBytes"": ""QQ==QQ==""}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fString"": ""\q""}"), "protobuf:json:malformed");
            testCase.verifyError(@() fromJson("{""fString"": ""a" + char(9) + "b""}"), "protobuf:json:malformed");
            testCase.verifyError(@() fromJson("{""fInt64"": 1.5e0}"), "protobuf:json:invalidValue");
            % A field named twice, by the same name or by JSON and proto name.
            testCase.verifyError(@() fromJson("{""fInt32"": 1, ""fInt32"": 2}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fInt32"": 1, ""f_int32"": 2}"), "protobuf:json:invalidValue");
            testCase.verifyError(@() fromJson("{""fInt32"": null, ""fInt32"": 2}"), "protobuf:json:invalidValue");
            % The error names what arrived.
            try
                fromJson("{""fInt32"": [1, 2]}");
            catch exception
                testCase.verifySubstring(exception.message, "an array");
            end
        end

        function jsonRejectsDigitsOfOtherScripts(testCase)
            % Arabic-Indic and full-width digits are no digits of JSON, wherever
            % a number may stand: as number, as text, in a list, in an exponent,
            % as key of a map, in times and in the number of an enum value.
            fromJson = dictionary("alltypes", @demo.alltypes.AllTypes.fromJson, ...
                "wellknown", @demo.wellknown.WellKnown.fromJson);
            cases = [
                "alltypes", "malformed", "{""fInt32"": 1#}"
                "alltypes", "malformed", "{""rInt32"": [1, 1#]}"
                "alltypes", "invalidValue", "{""fInt32"": ""#""}"
                "alltypes", "invalidValue", "{""fInt64"": ""-#""}"
                "alltypes", "invalidValue", "{""fUint64"": ""#""}"
                "alltypes", "invalidValue", "{""fInt64"": ""1e#""}"
                "alltypes", "invalidValue", "{""fDouble"": ""1.#""}"
                "alltypes", "invalidValue", "{""fColor"": ""#""}"
                "alltypes", "invalidValue", "{""rInt64"": [""1"", ""#""]}"
                "wellknown", "invalidValue", "{""names"": {""#"": ""a""}}"
                "wellknown", "invalidValue", "{""duration"": ""#s""}"
                "wellknown", "invalidValue", "{""duration"": ""1.#s""}"
                "wellknown", "invalidValue", "{""time"": ""20#-01-01T00:00:00Z""}"
                "wellknown", "invalidValue", "{""time"": ""2020-01-01T00:00:00.#Z""}"
                "wellknown", "invalidValue", "{""time"": ""2020-01-01T00:00:00+#:00""}"
                ];

            for idxCase = 1:height(cases)
                read = fromJson(cases(idxCase, 1));
                % The same text with the digits 0 to 9 is valid.
                read(replace(cases(idxCase, 3), "#", "12"));
                for digits = [string(char([0x0661 0x0662])), string(char([0xFF11 0xFF12]))]
                    text = replace(cases(idxCase, 3), "#", digits);
                    testCase.verifyError(@() read(text), "protobuf:json:" + cases(idxCase, 2), ...
                        text + " was not rejected.");
                end
            end
            testCase.verifyError(@() demo.alltypes.Color.fromName(string(char(0x0661))), "protobuf:enum:unknownName");
        end

        function jsonValueMustHaveTheKindOfItsField(testCase)
            fromJson = @demo.alltypes.AllTypes.fromJson;
            % A number where an object, an array or a text belongs, and the
            % reverse; null is no element of an array.
            texts = ["[1]", "1", "null", "{""fNested"": 1}", "{""rNested"": [null]}", "{""mCounts"": [1]}", ...
                "{""rInt32"": 1}", "{""rString"": ""a""}", "{""fString"": 1}", "{""fBytes"": 1}", ...
                "{""fDouble"": ""abc""}", "{""fDouble"": ""Inf""}", "{""fDouble"": [1]}", "{""rDouble"": [1, null]}", ...
                "{""fInt64"": 1e30}"];

            for text = texts
                testCase.verifyError(@() fromJson(text), "protobuf:json:invalidValue", text + " was accepted.");
            end
            % Zero stays zero with any exponent.
            testCase.verifyEqual(fromJson("{""fInt64"": 0e99}").f_int64, int64(0));
            % The error names what arrived.
            messageOf = @(text) testCase.errorMessage(@() fromJson(text));
            testCase.verifySubstring(messageOf("{""fString"": true}"), "true is not");
            testCase.verifySubstring(messageOf("{""fDouble"": {}}"), "an object");
            testCase.verifySubstring(messageOf("{""rString"": [null]}"), "null is not");
        end

        function boolKeysOfJsonMapsAreSpelledOut(testCase)
            fromJson = @demo.wellknown.WellKnown.fromJson;

            message = fromJson("{""flags"": {""true"": ""AQ=="", ""false"": ""Ag==""}}");

            testCase.verifyEqual(message.flags(true), {uint8(1)});
            testCase.verifyEqual(message.flags(false), {uint8(2)});
            for key = ["yes", "TRUE", "1"]
                testCase.verifyError(@() fromJson("{""flags"": {""" + key + """: """"}}"), ...
                    "protobuf:json:invalidValue", key + " was accepted.");
            end
        end

        function jsonNestingCountsMessages(testCase)
            % A message in a repeated field takes two brackets, [ and {. The
            % limit of 100 levels counts messages, as other libraries do.
            message = demo.alltypes.AllTypes.new();
            message.f_nested = GeneratorTest.nestedMessages(99);
            tooDeep = demo.alltypes.AllTypes.new();
            tooDeep.f_nested = GeneratorTest.nestedMessages(100);

            text = demo.alltypes.AllTypes.toJson(message);

            testCase.verifyEqual(demo.alltypes.AllTypes.fromJson(text), message);
            testCase.verifyError(@() demo.alltypes.AllTypes.fromJson(demo.alltypes.AllTypes.toJson(tooDeep)), ...
                "protobuf:json:malformed");
        end

        function jsonKnowsProtoNameOfRenamedField(testCase)
            % The field end of the proto file is end_ in MATLAB and finish in
            % JSON. JSON may use the JSON name or the proto name, nothing else.
            fromJson = @demo.escapes.Escapes.fromJson;
            info = demo.escapes.Escapes.schema();

            testCase.verifyEqual(info.fields(4).protoName, "end");
            testCase.verifyEqual(info.fields(4).name, "end_");
            testCase.verifyEqual(fromJson("{""end"": 1}").end_, int32(1));
            testCase.verifyEqual(fromJson("{""finish"": 2}").end_, int32(2));
            testCase.verifyError(@() fromJson("{""end_"": 3}"), "protobuf:json:unknownField");
        end

        function jsonCanIgnoreUnknownNames(testCase)
            text = "{""nope"": {""deep"": [1, 2]}, ""fColor"": ""COLOR_PINK"", ""fInt32"": 3}";

            message = demo.alltypes.AllTypes.fromJson(text, IgnoreUnknownFields=true);

            testCase.verifyEqual(message.f_int32, int32(3));
            testCase.verifyEqual(message.f_color, int32(0));
            % In an array and in a map, the unknown name is left out; a zero
            % in its place would be a value that nobody sent.
            list = demo.alltypes.AllTypes.fromJson("{""rColor"": [""COLOR_RED"", ""COLOR_PINK"", ""COLOR_BLUE""]}", ...
                IgnoreUnknownFields=true);
            testCase.verifyEqual(list.r_color, int32([1; 5]));
            none = demo.alltypes.AllTypes.fromJson("{""rColor"": [""COLOR_PINK""]}", IgnoreUnknownFields=true);
            testCase.verifyEmpty(none.r_color);
            map = demo.maps.Maps.fromJson("{""levels"": {""a"": ""LEVEL_LOW"", ""b"": ""LEVEL_HUGE""}}", ...
                IgnoreUnknownFields=true);
            testCase.verifyEqual(keys(map.levels), "a");
        end

        function serviceListsItsMethods(testCase)
            list = demo.wellknown.Search.rpcs();

            testCase.verifyEqual([list.name], ["Find", "Watch", "Upload", "Chat"]);
            testCase.verifyEqual(list(1).path, "/demo.wellknown.Search/Find");
            testCase.verifyEqual(list(3).outputClass, "google.protobuf.Empty");
            testCase.verifyEqual([list.isClientStreaming], [false, false, true, true]);
            testCase.verifyEqual([list.isServerStreaming], [false, true, false, true]);
            request = feval(list(1).inputClass + ".new");
            testCase.verifyEqual(request.query, "");
        end

        function serviceWithoutMethodsIsDescribed(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            protoFile = fullfile(folder, "idle.proto");
            writelines(["syntax = ""proto3"";"; "package idle;"; "service Idle {}"], protoFile);

            written = protogen.generate(protoFile, OutputFolder=fullfile(folder, "out"), Protoc=testCase.Protoc);
            testCase.applyFixture(PathFixture(fullfile(folder, "out")));

            testCase.verifySize(idle.Idle.rpcs(), [0 1]);
            source = join(readlines(written(1)), newline);
            testCase.verifySubstring(source, "The service has no methods.");
            testCase.verifyFalse(contains(source, "has the methods"));
        end

        function serviceNeedsItsMessageTypes(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            writelines(["syntax = ""proto3"";"; "package remote.types;"; "message Item {}"], ...
                fullfile(folder, "types.proto"));
            writelines(["syntax = ""proto3"";"; "package remote;"; "import ""types.proto"";"; ...
                "service Remote { rpc Get(remote.types.Item) returns (remote.types.Item); }"], ...
                fullfile(folder, "remote.proto"));
            % Without --include_imports, the set lacks the messages of types.proto.
            descriptorFile = fullfile(folder, "remote.binpb");
            quote = @protogen.internal.shellQuote;
            [status, output] = system(join([quote(testCase.Protoc), "--descriptor_set_out=" + quote(descriptorFile), ...
                "--proto_path=" + quote(folder), quote("remote.proto")], " "));
            testCase.assertEqual(status, 0, output);

            generate = @() protogen.generate(DescriptorSet=descriptorFile, OutputFolder=fullfile(folder, "out"));

            testCase.verifyError(generate, "protogen:generate:unknownType");
            testCase.verifyFalse(isfolder(fullfile(folder, "out")));
        end

        function withDefaultsFillsUnsetFields(testCase)
            % A field that is not set is [], so that it can be told from one
            % that is set. withDefaults returns what such a field stands for.
            filled = demo.defaults.Defaults.withDefaults(demo.defaults.Defaults.new());

            testCase.verifyEqual(filled.f_int32, int32(-7));
            % 64-bit defaults keep the digits that a double cannot hold.
            testCase.verifyEqual(filled.f_int64, -int64(9007199254740992) - 1);
            testCase.verifyEqual(filled.f_fixed64, uint64(9007199254740992) + 1);
            testCase.verifyEqual(filled.f_uint32, intmax("uint32"));
            testCase.verifyEqual(filled.f_uint64, intmax("uint64"));
            testCase.verifyEqual(filled.f_sint32, int32(-1));
            testCase.verifyEqual(filled.f_double, -1.5e300);
            testCase.verifyEqual(filled.f_float, single(0.1));
            testCase.verifyEqual(filled.f_infinite, -Inf);
            testCase.verifyEqual(filled.f_nan, single(NaN));
            testCase.verifyEqual(filled.f_bool, true);
            testCase.verifyEqual(filled.f_string, "a""b" + newline + "c" + char(228));
            testCase.verifyEqual(filled.f_bytes, uint8([0 1 255 10 97 92]));
            testCase.verifyEqual(filled.f_shade, int32(1));
            % Without a default in the schema: the first value of the enum,
            % which need not be zero, and the zero of the type.
            testCase.verifyEqual(filled.plain_shade, int32(3));
            testCase.verifyEqual(filled.plain_string, "");
            testCase.verifyEqual(filled.plain_bytes, zeros(1, 0, "uint8"));
            testCase.verifyEqual(filled.plain_double, 0);
            testCase.verifyEqual(filled.plain_bool, false);
            % Not filled: a message that is not set and the members of a oneof.
            testCase.verifyEmpty(filled.inner);
            testCase.verifyEmpty(filled.chosen_number);
            testCase.verifyEmpty(filled.chosen_text);
            % Editions and proto3 optional work alike; proto2 required too.
            testCase.verifyEqual(demo.modern.Modern.withDefaults(struct()).with_default, "fallback");
            testCase.verifyEqual(demo.alltypes.AllTypes.withDefaults(struct()).o_string, "");
            legacy = demo.legacy.Legacy.withDefaults(struct());
            testCase.verifyEqual({legacy.id, legacy.count, legacy.level}, {"", int32(7), int32(2)});
        end

        function withDefaultsKeepsWhatIsSet(testCase)
            message = demo.defaults.Defaults.new();
            message.f_int32 = int32(0);
            message.f_string = "";
            message.plain_bytes = zeros(1, 0, "uint8");
            message.inner = demo.defaults.Defaults.Inner.new();
            deep = demo.defaults.Defaults.Inner.new();
            deep.depth = int32(1);
            message.inners = [deep; demo.defaults.Defaults.Inner.new()];
            message.inner_by_name("a") = demo.defaults.Defaults.Inner.new();
            message.chosen_text = "x";

            filled = demo.defaults.Defaults.withDefaults(message);

            % A value that is set stays, also if it is the zero of its type.
            testCase.verifyEqual(filled.f_int32, int32(0));
            testCase.verifyEqual(filled.f_string, "");
            testCase.verifyEqual(filled.plain_bytes, zeros(1, 0, "uint8"));
            % Embedded messages that are set are filled as well.
            testCase.verifyEqual(filled.inner.depth, int32(5));
            testCase.verifyEqual([filled.inners.depth], int32([1 5]));
            testCase.verifyEqual(filled.inner_by_name("a").depth, int32(5));
            % The member of the oneof that is set still tells the case.
            testCase.verifyEqual(filled.chosen_text, "x");
            testCase.verifyEmpty(filled.chosen_number);
            % A message may lack fields, as for encode, also an embedded one.
            partial = demo.defaults.Defaults.withDefaults(struct("f_bool", false, "inner", struct()));
            testCase.verifyEqual(partial.f_bool, false);
            testCase.verifyEqual(partial.f_int32, int32(-7));
            testCase.verifyEqual(partial.inner.depth, int32(5));
            testCase.verifyError(@() demo.defaults.Defaults.withDefaults(struct("nope", 1)), ...
                "protobuf:message:unknownField");
        end

        function getReturnsValueOrDefault(testCase)
            get = @demo.defaults.Defaults.get;
            message = demo.defaults.Defaults.new();
            message.f_string = "";
            message.plain_double = 2.5;
            message.chosen_text = "x";

            % A field that is set yields its value, also the zero of its type;
            % one that is not set yields what it stands for.
            testCase.verifyEqual(get(message, "plain_double"), 2.5);
            testCase.verifyEqual(get(message, "f_string"), "");
            testCase.verifyEqual(get(message, "f_int32"), int32(-7));
            testCase.verifyEqual(get(message, "f_uint64"), intmax("uint64"));
            testCase.verifyEqual(get(message, "plain_shade"), int32(3));
            testCase.verifyEqual(get(message, "plain_bytes"), zeros(1, 0, "uint8"));
            % The message itself still tells that the field is not set.
            testCase.verifyEmpty(message.f_int32);
            % A message field that is not set yields a new message, so that
            % its fields can be asked for in turn.
            inner = get(message, "inner");
            testCase.verifyEqual(inner, demo.defaults.Defaults.Inner.new());
            testCase.verifyEqual(demo.defaults.Defaults.Inner.get(inner, "depth"), int32(5));
            % Every member of a oneof has a value, the set one its own.
            testCase.verifyEqual(get(message, "chosen_text"), "x");
            testCase.verifyEqual(get(message, "chosen_number"), int32(9));
            % Repeated fields and maps are returned as they are.
            testCase.verifyEqual(get(message, "inners"), message.inners);
            testCase.verifyEqual(get(message, "inner_by_name"), message.inner_by_name);
            % A message may lack fields, as for encode; a name must exist.
            testCase.verifyEqual(get(struct("f_bool", false), "f_bool"), false);
            testCase.verifyEqual(get(struct(), "f_bool"), true);
            testCase.verifyError(@() get(message, "nope"), "protobuf:message:unknownField");
            testCase.verifyError(@() google.protobuf.Empty.get(struct(), "nope"), "protobuf:message:unknownField");
            % proto3: a field without presence holds its value already.
            testCase.verifyEqual(demo.alltypes.AllTypes.get(struct(), "f_int32"), int32(0));
            testCase.verifyEqual(demo.alltypes.AllTypes.get(struct(), "o_string"), "");
        end

        function schemaNamesDefaultValues(testCase)
            defaultOf = @(info, name) info.fields([info.fields.name] == name).defaultValue;
            defaults = demo.defaults.Defaults.schema();
            alltypes = demo.alltypes.AllTypes.schema();

            testCase.verifyEqual(defaultOf(defaults, "f_int32"), int32(-7));
            testCase.verifyEqual(defaultOf(defaults, "chosen_number"), int32(9));
            testCase.verifyEqual(defaultOf(alltypes, "f_int64"), int64(0));
            testCase.verifyEqual(defaultOf(alltypes, "f_color"), int32(0));
            % Message, repeated and map fields have none.
            testCase.verifyEqual(defaultOf(defaults, "inner"), []);
            testCase.verifyEqual(defaultOf(alltypes, "r_int32"), []);
            testCase.verifyEqual(defaultOf(alltypes, "m_counts"), []);
        end

        function invalidDefaultOfSchemaIsRejected(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            generate = @(descriptorFile) protogen.generate(DescriptorSet=descriptorFile, OutputFolder=fullfile(folder, "out"));
            % protoc checks the defaults of a proto file. A descriptor set may
            % come from anywhere; its default must not become code as it is.
            % Field 1 of Modern is an int32, field 9 an enum.
            for idxField = [1 9]
                descriptorFile = testCase.editedDescriptorSet(folder, ...
                    @(fileSet) setDefault(fileSet, idxField, "1); disp(""x""); ("));
                testCase.verifyError(@() generate(descriptorFile), "protogen:generate:invalidDefault");
            end
            % An Arabic-Indic digit is no digit of an integer.
            descriptorFile = testCase.editedDescriptorSet(folder, ...
                @(fileSet) setDefault(fileSet, 1, string(char(0x0661))));
            testCase.verifyError(@() generate(descriptorFile), "protogen:generate:invalidDefault");
            testCase.verifyFalse(isfolder(fullfile(folder, "out")));

            function fileSet = setDefault(fileSet, idxField, defaultValue)
                fileSet.file(end).message_type(1).field(idxField).default_value = defaultValue;
            end
        end

        function bytesDefaultMayUseHexEscapes(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            % protoc writes the default of a bytes field with octal escapes;
            % the escapes of C also know the hexadecimal form.
            descriptorFile = fullfile(folder, "defaults.binpb");
            testCase.writeDescriptorSet(descriptorFile, "defaults.proto");
            fileSet = protogen.descriptor.FileDescriptorSet.decode(protogen.internal.readBytes(descriptorFile));
            fields = fileSet.file(end).message_type(1).field;
            fileSet.file(end).message_type(1).field([fields.name] == "f_bytes").default_value = "\x41\x4aZ\t";
            protogen.internal.writeBytes(descriptorFile, protogen.descriptor.FileDescriptorSet.encode(fileSet));

            protogen.generate(DescriptorSet=descriptorFile, OutputFolder=fullfile(folder, "out"));

            source = join(readlines(fullfile(folder, "out", "+demo", "+defaults", "Defaults.m")), newline);
            testCase.verifySubstring(source, "uint8([65 74 90 9])");
        end

        function schemaDescribesFields(testCase)
            info = demo.wellknown.WellKnown.schema();

            testCase.verifyEqual(info.fullName, "demo.wellknown.WellKnown");
            field = info.fields([info.fields.name] == "durations");
            testCase.verifyEqual(field.jsonName, "durations");
            testCase.verifyTrue(field.isMap);
            testCase.verifyEqual(field.keyType, "string");
            testCase.verifyEqual(field.className, "google.protobuf.Duration");
        end

        function generateNeedsInput(testCase)
            % No proto file and no descriptor set: another cause than a
            % descriptor set without files, hence another identifier.
            testCase.verifyError(@() protogen.generate(), "protogen:generate:noInput");
        end

        function unusableInputIsReported(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            broken = fullfile(folder, "broken.proto");
            writelines(["syntax = ""proto3"";"; "package demo.broken;"; "message Broken { int32 id = ; }"], broken);
            emptySet = fullfile(folder, "empty.binpb");
            protogen.internal.writeBytes(emptySet, zeros(1, 0, "uint8"));
            modernSet = fullfile(folder, "modern.binpb");
            testCase.writeDescriptorSet(modernSet, "modern.proto");
            generate = @(varargin) protogen.generate(varargin{:}, OutputFolder=outputFolder);

            testCase.verifyError(@() generate(fullfile(folder, "missing.proto"), Protoc=testCase.Protoc), ...
                "protogen:generate:fileNotFound");
            testCase.verifyError(@() generate(DescriptorSet=fullfile(folder, "missing.binpb")), ...
                "protogen:generate:fileNotFound");
            testCase.verifyError(@() generate(DescriptorSet=emptySet), "protogen:generate:noFiles");
            % A name that the descriptor set does not hold.
            testCase.verifyError(@() generate("other.proto", DescriptorSet=modernSet), "protogen:generate:fileNotFound");
            % What protoc objects to reaches the caller with its text.
            testCase.verifyError(@() generate(broken, Protoc=testCase.Protoc), "protogen:protoc:failed");
            testCase.verifySubstring(testCase.errorMessage(@() generate(broken, Protoc=testCase.Protoc)), "broken.proto");
            testCase.verifyError(@() protogen.internal.writeBytes(fullfile(folder, "missing", "file.binpb"), uint8(1)), ...
                "protogen:generate:fileNotWritable");
            testCase.verifyFalse(isfolder(outputFolder));
        end

        function fileWithoutPackageNeedsNamespace(testCase)
            import matlab.unittest.fixtures.CurrentFolderFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            writelines(["syntax = ""proto3"";"; "message Plain { int32 id = 1; }"], fullfile(folder, "plain.proto"));
            % The file is named without a folder: protoc then searches the current one.
            testCase.applyFixture(CurrentFolderFixture(folder));
            generate = @(varargin) protogen.generate("plain.proto", varargin{:}, OutputFolder="out", Protoc=testCase.Protoc);

            testCase.verifyError(@() generate(), "protogen:generate:missingNamespace");
            generate(Namespace="plain");

            testCase.verifyTrue(isfile(fullfile(folder, "out", "+plain", "Plain.m")));
            testCase.verifyTrue(isfile(fullfile(folder, "out", "+plain", "+runtime", "typeRegistry.m")));
        end

        function protocIsFoundThroughEnvironmentVariable(testCase)
            % Without a named protoc, the one of the environment variable
            % PROTOC comes before the ones on the system path.
            testCase.addTeardown(@setenv, "PROTOC", getenv("PROTOC"));
            setenv("PROTOC", testCase.Protoc);

            testCase.verifyEqual(protogen.internal.findProtoc(), testCase.Protoc);
        end

        function namedProtocIsNotReplaced(testCase)
            % A protoc that is named but does not run must not be replaced
            % silently by another one, which may be another version.
            testCase.verifyError(@() protogen.internal.findProtoc("/no/such/protoc"), "protogen:protoc:notFound");
            testCase.verifyEqual(protogen.internal.findProtoc(testCase.Protoc), testCase.Protoc);
        end

        function namespaceReplacesPackageOfNamedFiles(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % protoc lists imported files first, whatever the order of the
            % call. The option Namespace must follow the named files instead.
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            writelines(["syntax = ""proto3"";"; "package one;"; "message A { int32 x = 1; }"], fullfile(folder, "a.proto"));
            writelines(["syntax = ""proto3"";"; "package two;"; "import ""a.proto"";"; ...
                "message B { one.A a = 1; }"], fullfile(folder, "b.proto"));
            writelines(["syntax = ""proto3"";"; "package one;"; "message C { int32 x = 1; }"], fullfile(folder, "c.proto"));

            testCase.verifyEqual(classesFor("b.proto", "first"), ["+one/A.m"; "+x/B.m"]);
            % a.proto and c.proto share the package that is replaced.
            testCase.verifyEqual(classesFor(["c.proto", "a.proto"], "second"), ["+x/A.m"; "+x/C.m"]);
            testCase.verifyError(@() classesFor(["b.proto", "a.proto"], "third"), ...
                "protogen:generate:ambiguousNamespace");

            function names = classesFor(protoNames, outputName)
                outputFolder = fullfile(folder, outputName);
                protogen.generate(fullfile(folder, protoNames), Namespace="x", OutputFolder=outputFolder, ...
                    Protoc=testCase.Protoc);
                names = testCase.generatedNames(outputFolder);
                names = names(~contains(names, "runtime"));
            end
        end

        function warningsOfProtocAreShown(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            protoFile = fullfile(folder, "unused.proto");
            generate = @() protogen.generate(protoFile, OutputFolder=fullfile(folder, "out"), Protoc=testCase.Protoc);
            lines = ["syntax = ""proto3"";"; "package demo.unused;"; "import ""google/protobuf/any.proto"";"; "message M {}"];

            writelines(lines, protoFile);
            written = testCase.verifyWarning(generate, "protogen:protoc:warning");
            testCase.verifySubstring(lastwarn, "google/protobuf/any.proto is unused");
            testCase.verifyTrue(all(isfile(written)));
            writelines(lines([1 2 4]), protoFile);
            testCase.verifyWarningFree(generate);
        end

        function shellQuoteProtectsArguments(testCase)
            quote = @protogen.internal.shellQuote;

            testCase.verifyEqual(quote(["a b", "it's $(x)"], false), ["'a b'", "'it'\''s $(x)'"]);
            testCase.verifyEqual(quote(["a b", "C:\dir\"], true), ["""a b""", """C:\dir\\"""]);
            testCase.verifyError(@() quote("a""b", true), "protogen:protoc:invalidArgument");
        end

        function shellDoesNotExpandNames(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % In double quotes, a shell of Unix would replace $(exit 1) by
            % nothing and protoc would not find the file.
            folder = fullfile(testCase.applyFixture(TemporaryFolderFixture).Folder, "it's $(exit 1) $HOME");
            mkdir(folder);
            protoFile = fullfile(folder, "probe.proto");
            writelines(["syntax = ""proto3"";"; "package demo.shell;"; "message Probe { int32 a = 1; }"], protoFile);

            files = protogen.generate(protoFile, OutputFolder=fullfile(folder, "out"), Protoc=testCase.Protoc);

            testCase.verifyTrue(all(isfile(files)));
            testCase.verifyTrue(any(endsWith(files, "Probe.m")));
        end

        function fileNamesAreNoArgumentsOfProtoc(testCase)
            import matlab.unittest.fixtures.CurrentFolderFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % protoc reads arguments from the file args.proto if it is given
            % the name @args.proto, e.g. to start a plugin, and takes a name
            % with a hyphen in front for an option.
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            testCase.applyFixture(CurrentFolderFixture(folder));
            mkdir("@sub");
            source = ["syntax = ""proto3"";"; "package demo.names;"; "message Probe { int32 a = 1; }"];

            for name = ["@args.proto", "@sub/args.proto", "-oargs.proto", "--args.proto"]
                writelines(source, name);
                files = protogen.generate(name, OutputFolder="out", Protoc=testCase.Protoc);
                testCase.verifyTrue(any(endsWith(files, "Probe.m")), name + " was not translated.");
                rmdir("out", "s");
            end
        end

        function folderThatProtocWouldSplitIsNamed(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            splitFolder = fullfile(folder, "a" + pathsep + "b");
            other = fullfile(folder, "other");
            mkdir(splitFolder);
            mkdir(other);
            protoFile = fullfile(splitFolder, "probe.proto");
            writelines(["syntax = ""proto3"";"; "package demo.split;"; "message Probe { int32 a = 1; }"], protoFile);
            generate = @(varargin) protogen.generate(protoFile, varargin{:}, OutputFolder=fullfile(folder, "out"), ...
                Protoc=testCase.Protoc);

            testCase.verifyError(@() generate(), "protogen:generate:invalidFolder");
            testCase.verifyError(@() generate(ProtoPath=[folder, splitFolder]), "protogen:generate:invalidFolder");
            testCase.verifySubstring(testCase.errorMessage(@() generate()), splitFolder);
            % The message names this way out. A list of folders in one text
            % is no folder and still works.
            testCase.verifyTrue(any(endsWith(generate(ProtoPath=folder), "Probe.m")));
            testCase.verifyTrue(any(endsWith(generate(ProtoPath=other + pathsep + folder), "Probe.m")));
        end

        function errorLeavesNoPartialOutput(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % The field delimited of Modern refers to a type that the set does
            % not hold any more. Nothing must be written then, not even the
            % runtime, and a message without fields still checks its bytes.
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            descriptorFile = testCase.editedDescriptorSet(folder, @removeNestedTypes);
            outputFolder = fullfile(folder, "out");

            testCase.verifyError(@() protogen.generate(DescriptorSet=descriptorFile, OutputFolder=outputFolder), ...
                "protogen:generate:unknownType");
            testCase.verifyFalse(isfolder(outputFolder));
            testCase.verifyError(@() google.protobuf.Empty.decode(uint8(255)), "protobuf:wire:malformed");
            testCase.verifyEqual(google.protobuf.Empty.decode(uint8([8 1])).unknownFields, uint8([8 1]));

            function fileSet = removeNestedTypes(fileSet)
                fileSet.file(end).message_type(1).nested_type = [];
            end
        end

        function namesOfSchemaAreValidated(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            % protoc accepts two messages that differ only in case, but the
            % file systems of Windows and macOS hold only one of the classes.
            protoFile = fullfile(folder, "clash.proto");
            writelines(["syntax = ""proto3"";"; "package demo.clash;"; "message Foo {}"; "message foo {}"], protoFile);
            generate = @(varargin) protogen.generate(varargin{:}, OutputFolder=fullfile(folder, "out"));

            testCase.verifyError(@() generate(protoFile, Protoc=testCase.Protoc), "protogen:generate:nameClash");
            % A descriptor set may come from anywhere. Its names become file
            % names, so they must not leave the output folder or break MATLAB.
            % A file name of 254 characters leaves no room for ".m".
            for name = ["../../outside", "end", "a b", string(repmat('x', 1, 254))]
                descriptorFile = testCase.editedDescriptorSet(folder, @(fileSet) renameFirstMessage(fileSet, name));
                testCase.verifyError(@() generate(DescriptorSet=descriptorFile), "protogen:generate:invalidName", ...
                    "The message name " + name + " was accepted.");
            end
            descriptorFile = testCase.editedDescriptorSet(folder, @(fileSet) fileSet);
            testCase.verifyError(@() generate(DescriptorSet=descriptorFile, Namespace="a/../b"), ...
                "protogen:generate:invalidName");
            % protoc names every type once; another source of a descriptor set might not.
            descriptorFile = testCase.editedDescriptorSet(folder, @repeatFirstMessage);
            testCase.verifyError(@() generate(DescriptorSet=descriptorFile), "protogen:generate:nameClash");
            descriptorFile = testCase.editedDescriptorSet(folder, @(fileSet) fileSet);
            % The namespace of a class holds its nested types, not the runtime.
            testCase.verifyError(@() generate(DescriptorSet=descriptorFile, RuntimeNamespace="demo.modern.Modern"), ...
                "protogen:generate:nameClash");
            testCase.verifyError(@() generate(DescriptorSet=descriptorFile, RuntimeNamespace="demo.modern.Modern.runtime"), ...
                "protogen:generate:nameClash");
            testCase.verifyFalse(isfolder(fullfile(folder, "out")), "Files were written although a name is invalid.");

            function fileSet = renameFirstMessage(fileSet, name)
                fileSet.file(end).message_type(1).name = name;
            end

            function fileSet = repeatFirstMessage(fileSet)
                fileSet.file(end).message_type(end + 1) = fileSet.file(end).message_type(1);
            end
        end

        function nestedTypesKeepTheirNames(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            % Types on three levels with the names of google/api/metric.proto,
            % which would not fit into one class name of 63 characters, and a
            % message OuterInner next to Outer.Inner.
            protoFile = fullfile(folder, "nested.proto");
            writelines(["syntax = ""proto3"";"; "package nested;"; "message MetricDescriptor {"; ...
                "  message MetricDescriptorMetadata {"; ...
                "    enum TimeSeriesResourceHierarchyLevel { LEVEL_UNSPECIFIED = 0; LEVEL_PROJECT = 1; }"; ...
                "    TimeSeriesResourceHierarchyLevel level = 1;"; ...
                "    map<string, int32> counts_by_time_series_resource_hierarchy = 2;"; "  }"; ...
                "  MetricDescriptorMetadata metadata = 1;"; "}"; ...
                "message Outer { message Inner { int32 id = 1; } Inner inner = 1; }"; ...
                "message OuterInner { string label = 1; }"], protoFile);

            written = protogen.generate(protoFile, OutputFolder=outputFolder, Protoc=testCase.Protoc);
            testCase.applyFixture(PathFixture(outputFolder));

            % A nested type is a class in the namespace of its message: the
            % folder +Outer next to Outer.m.
            names = replace(extractAfter(written(~contains(written, "+runtime")), strlength(outputFolder) + 1), ...
                filesep, "/");
            metadata = "+nested/+MetricDescriptor/+MetricDescriptorMetadata/";
            testCase.verifyEqual(sort(names), sort(["+nested/MetricDescriptor.m"; ...
                "+nested/+MetricDescriptor/MetricDescriptorMetadata.m"; ...
                metadata + "TimeSeriesResourceHierarchyLevel.m"; ...
                metadata + "CountsByTimeSeriesResourceHierarchyEntry.m"; ...
                "+nested/Outer.m"; "+nested/+Outer/Inner.m"; "+nested/OuterInner.m"]));
            % The classes are called by their names of the schema.
            message = nested.MetricDescriptor.new();
            message.metadata = nested.MetricDescriptor.MetricDescriptorMetadata.new();
            message.metadata.level = ...
                nested.MetricDescriptor.MetricDescriptorMetadata.TimeSeriesResourceHierarchyLevel.fromName("LEVEL_PROJECT");
            message.metadata.counts_by_time_series_resource_hierarchy("a") = int32(2);
            decoded = nested.MetricDescriptor.decode(nested.MetricDescriptor.encode(message));
            testCase.verifyEqual(decoded.metadata.level, int32(1));
            testCase.verifyEqual(decoded.metadata.counts_by_time_series_resource_hierarchy("a"), int32(2));
            text = "{""metadata"":{""level"":""LEVEL_PROJECT"",""countsByTimeSeriesResourceHierarchy"":{""a"":2}}}";
            testCase.verifyEqual(nested.MetricDescriptor.toJson(decoded), text);
            testCase.verifyEqual(nested.MetricDescriptor.fromJson(text).metadata.level, int32(1));
            info = nested.MetricDescriptor.MetricDescriptorMetadata.schema();
            testCase.verifyEqual(info.className, "nested.MetricDescriptor.MetricDescriptorMetadata");
            testCase.verifyEqual(info.fields(1).className, ...
                "nested.MetricDescriptor.MetricDescriptorMetadata.TimeSeriesResourceHierarchyLevel");
            % Outer.Inner and OuterInner are two classes.
            outer = nested.Outer.decode(nested.Outer.encode(struct("inner", struct("id", 4))));
            testCase.verifyEqual(outer.inner.id, int32(4));
            testCase.verifyEqual(nested.OuterInner.new().label, "");
            registry = nested.runtime.typeRegistry();
            testCase.verifyEqual(registry("nested.Outer.Inner"), "nested.Outer.Inner");
        end

        function namesThatCollideAfterRenamingAreRejected(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            generate = @(protoFile) protogen.generate(protoFile, OutputFolder=fullfile(folder, "out"), ...
                Protoc=testCase.Protoc);
            % A type that is nested in Outer becomes a class in the namespace
            % of Outer, where MATLAB finds it before the static method decode
            % of the class Outer.
            classes = fullfile(folder, "classes.proto");
            writelines(["syntax = ""proto3"";"; "package demo.collide;"; "message Outer { message decode {} }"], ...
                classes);
            % The keyword end becomes the field end_, which exists already.
            % proto3 would reject the two fields for their JSON names.
            fields = fullfile(folder, "fields.proto");
            writelines(["syntax = ""proto2"";"; "package demo.collide;"; ...
                "message Fields { optional int32 end = 1; optional int32 end_ = 2; }"], fields);

            testCase.verifyError(@() generate(classes), "protogen:generate:nameClash");
            testCase.verifyError(@() generate(fields), "protogen:generate:nameClash");
            testCase.verifyFalse(isfolder(fullfile(folder, "out")), "Files were written although a name is invalid.");
        end

        function namesMayBeAsLongAsMatlabAllows(testCase)
            % The limit is the one of the release that runs this test: 63
            % characters before R2025a, 2048 since then. The names of types
            % and packages are also names of files.
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            protoFile = fullfile(folder, "long.proto");
            nMaxType = min(namelengthmax, 253);
            % A leading underscore costs two characters more: _a becomes x_a_.
            plain = longName("p", namelengthmax);
            renamed = longName("_", namelengthmax - 2);
            package = longName("q", min(namelengthmax, 100));
            message = longName("M", nMaxType);
            enum = longName("E", nMaxType);

            tooLong = [package, message, enum, plain, renamed];
            tooLong(1) = longName("q", nMaxType + 1);
            tooLong(2:5) = tooLong(2:5) + "a";
            for idxName = 1:numel(tooLong)
                names = [package, message, enum, plain, renamed];
                names(idxName) = tooLong(idxName);
                writeSchema(names);
                testCase.verifyError(@() generate(), "protogen:generate:invalidName", "Name " + idxName);
            end
            testCase.verifyFalse(isfolder(outputFolder), "Files were written although a name is invalid.");

            writeSchema([package, message, enum, plain, renamed]);
            generate();
            testCase.applyFixture(PathFixture(outputFolder));
            call = @(method, varargin) feval(package + "." + message + "." + method, varargin{:});
            value = call("new");
            testCase.verifyEqual(string(fieldnames(value)), [plain; "x" + renamed + "_"; "kind"; "unknownFields"]);
            value.(plain) = int32(1);
            value.("x" + renamed + "_") = int32(2);
            value.kind = feval(package + "." + enum + ".fromName", "ONE");
            testCase.verifyEqual(call("encode", value), uint8([8 1 16 2 24 1]));
            testCase.verifyEqual(call("decode", call("encode", value)), value);
            testCase.verifyEqual(call("fromJson", call("toJson", value)), value);

            function name = longName(start, nCharacters)
                name = start + string(repmat('a', 1, nCharacters - 1));
            end

            function writeSchema(names)
                writelines(["syntax = ""proto3"";"; "package " + names(1) + ";"; ...
                    "message " + names(2) + " {"; "  int32 " + names(4) + " = 1;"; "  int32 " + names(5) + " = 2;"; ...
                    "  " + names(3) + " kind = 3;"; "}"; ...
                    "enum " + names(3) + " { ZERO = 0; ONE = 1; }"], protoFile);
            end

            function generate()
                protogen.generate(protoFile, OutputFolder=outputFolder, Protoc=testCase.Protoc);
            end
        end

        function typeMustNotReplaceRuntimeFunction(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            protoFile = fullfile(folder, "outer.proto");
            writelines(["syntax = ""proto3"";"; "package demo.rt;"; "import ""inner.proto"";"; ...
                "message Outer { demo.rt.runtime.Inner inner = 1; }"], protoFile);
            generate = @(varargin) protogen.generate(protoFile, varargin{:}, OutputFolder=outputFolder, Protoc=testCase.Protoc);
            % Windows and macOS hold splitfields.m and splitFields.m as one file.
            for name = ["splitFields", "splitfields", "typeRegistry"]
                writeInner(name);
                testCase.verifyError(@() generate(), "protogen:generate:nameClash", name);
            end
            testCase.verifyFalse(isfolder(outputFolder), "Files were written although a name is invalid.");

            % Another namespace for the runtime solves it, and other types
            % may lie next to the runtime functions.
            generate(RuntimeNamespace="demo.rt.functions");
            rmdir(outputFolder, "s");
            writeInner("Other");
            generate();
            testCase.applyFixture(PathFixture(outputFolder));
            bytes = uint8([10 2 8 1]);
            testCase.verifyEqual(demo.rt.Outer.encode(demo.rt.Outer.decode(bytes)), bytes);

            function writeInner(name)
                writelines(["syntax = ""proto3"";"; "package demo.rt.runtime;"; "message Inner { " + name + " a = 1; }"; ...
                    "message " + name + " { int32 a = 1; }"], fullfile(folder, "inner.proto"));
            end
        end

        function namesThatNoClassCanHaveAreRejected(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            protoFile = fullfile(folder, "names.proto");
            generate = @() protogen.generate(protoFile, OutputFolder=outputFolder, Protoc=testCase.Protoc);
            kinds = ["message", "enum", "service"];
            bodies = ["{ int32 a = 1; }", "{ ZERO = 0; }", "{}"];
            % The methods come from generated classes, so that this test finds
            % a new one that is missing in the list of validateNames.
            classes = [?demo.modern.Modern, ?demo.modern.Shape, ?demo.wellknown.Search];
            for idxKind = 1:numel(kinds)
                methodList = classes(idxKind).MethodList;
                isOwn = [methodList.Static] & [methodList.DefiningClass] == classes(idxKind) ...
                    & ~ismember({methodList.Name}, "empty");
                ownNames = string({methodList(isOwn).Name});
                testCase.assertNotEmpty(ownNames);
                reserved = ["ans", "enumeration", "events", "methods", "properties"];
                identifiers = "protogen:generate:" + [repmat("nameClash", size(ownNames)), repmat("invalidName", size(reserved))];
                names = [ownNames, reserved];
                for idxName = 1:numel(names)
                    writelines(["syntax = ""proto3"";"; "package demo.names;"; ...
                        kinds(idxKind) + " " + names(idxName) + " " + bodies(idxKind)], protoFile);
                    testCase.verifyError(generate, identifiers(idxName), kinds(idxKind) + " " + names(idxName));
                end
            end
            testCase.verifyFalse(isfolder(outputFolder), "Files were written although a name is invalid.");

            % The usual spelling with a capital letter, a method of another
            % kind of class, and a package with a reserved name are allowed.
            writelines(["syntax = ""proto3"";"; "package demo.events;"; "message Events { Schema first = 1; values second = 2; }"; ...
                "message Schema { int32 a = 1; }"; "message values { int32 a = 1; }"; "enum Methods { ZERO = 0; }"], protoFile);
            generate();
            testCase.applyFixture(PathFixture(outputFolder));
            message = demo.events.Events.fromJson("{""first"":{""a"":1},""second"":{""a"":2}}");
            testCase.verifyEqual(demo.events.Events.encode(message), uint8([10 2 8 1, 18 2 8 2]));
            testCase.verifyEqual(demo.events.Methods.toName(0), "ZERO");
        end

        function packageMayBeNamedLikeAVariable(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            % decode and encode have variables of the names items and message
            % and import the function writeDelimited. MATLAB would take
            % items.Item.decode for a use of the variable.
            packages = ["items", "message", "writeDelimited"];
            for name = packages
                writelines(["syntax = ""proto3"";"; "package " + name + ";"; "message Item { int32 a = 1; }"; ...
                    "message Cart { Item first = 1; repeated Item list = 2; map<string, Item> by_name = 3;"; ...
                    "  oneof choice { Item one = 4; string other = 5; } }"], fullfile(folder, name + ".proto"));
            end
            % Another package that uses a type of such a package is affected as well.
            writelines(["syntax = ""proto3"";"; "package shop;"; "import ""items.proto"";"; ...
                "message Order { repeated items.Item list = 1; }"; ...
                "message Note { string text = 1 [json_name = ""feval(""]; }"], fullfile(folder, "shop.proto"));
            % Every file on its own, because each has a runtime of its own.
            for name = [packages, "shop"]
                protogen.generate(fullfile(folder, name + ".proto"), OutputFolder=outputFolder, Protoc=testCase.Protoc);
            end
            testCase.applyFixture(PathFixture(outputFolder));
            bytes = uint8([10 2 8 1, 18 2 8 2, 18 2 8 3, 26 7 10 1 107 18 2 8 4, 34 2 8 5]);

            for name = packages
                cart = feval(name + ".Cart.decode", bytes);
                testCase.verifyEqual([cart.first.a, cart.list.a, cart.by_name("k").a, cart.one.a], int32(1:5), name);
                testCase.verifyEqual(feval(name + ".Cart.encode", cart), bytes, name);
                testCase.verifyEqual(feval(name + ".Cart.fromJson", feval(name + ".Cart.toJson", cart)), cart, name);
            end
            order = shop.Order.decode(uint8([10 2 8 7]));
            testCase.verifyEqual(order.list.a, int32(7));
            % Whoever passes on the files that MATLAB names as required must
            % also get the classes that are called by their name as text.
            for user = [fullfile("+items", "Cart.m"), fullfile("+shop", "Order.m")]
                files = string(matlab.codetools.requiredFilesAndProducts(fullfile(outputFolder, user)));
                testCase.verifyTrue(any(endsWith(files, filesep + "Item.m")), user + " needs Item.m.");
            end
            % A schema that only holds the text feval( calls nothing by name.
            testCase.verifyFalse(contains(fileread(fullfile(outputFolder, "+shop", "Note.m")), ["%#function", "%#ok"]));
            issues = codeIssues(outputFolder);
            testCase.verifyEmpty(issues.Issues, formattedDisplayText(issues.Issues));
        end

        function everyVariableNameCanBeAPackage(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % The generator keeps a list of the names that decode and encode
            % use, see methodCall in emitMessage. This test takes the names
            % from the generated code, so that it finds one that is missing
            % in the list: no class of a package with such a name may be
            % called directly.
            names = testCase.namesInDecodeAndEncode(fullfile(testCase.OutputFolder, "+demo"));
            testCase.assertTrue(all(ismember(["items", "idxMembers", "isNamed", "nLevels", "tagValues", "writeGroup"], names)));
            descriptorFile = fullfile(testCase.applyFixture(TemporaryFolderFixture).Folder, "all.binpb");
            testCase.writeDescriptorSet(descriptorFile, ["alltypes.proto", "legacy.proto", "maps.proto"]);
            fileSet = protogen.descriptor.FileDescriptorSet.decode(protogen.internal.readBytes(descriptorFile));
            types = protogen.internal.collectTypes(fileSet.file, "", "");
            % The types that the files import, e.g. Timestamp, keep their names.
            classNames = [types.className];
            idxDemo = find(startsWith(classNames, "demo."));
            idxMessages = idxDemo([types(idxDemo).kind] == "message");

            for name = names
                for idxType = idxDemo
                    types(idxType).className = name + extractAfter(classNames(idxType), "demo");
                end
                directCall = "(?<![\w.""])" + name + "\.[\w.]+\.(new|decode|encode)\(";
                for idxType = idxMessages
                    lines = protogen.internal.emitMessage(types(idxType), types, "demo.runtime");
                    testCase.verifyEmpty(regexp(join(lines, newline), directCall, "once"), ...
                        name + " is missing in the list of methodCall, see " + classNames(idxType) + ".");
                end
            end
        end

        function fieldMayBeNamedLikeTheUnknownFields(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            protoFile = fullfile(folder, "reserved.proto");
            writelines(["syntax = ""proto3"";"; "package reservedname;"; "message Holder { string unknownFields = 1; }"; ...
                "message Wider { string unknownFields = 1; int32 extra = 2; }"], protoFile);
            protogen.generate(protoFile, OutputFolder=fullfile(folder, "out"), Protoc=testCase.Protoc);
            testCase.applyFixture(PathFixture(fullfile(folder, "out")));
            bytes = reservedname.Wider.encode(struct("unknownFields", "text", "extra", 9));

            holder = reservedname.Holder.decode(bytes);

            % The bytes of the unknown fields move to a field with another name.
            testCase.verifyEqual(holder.unknownFields, "text");
            testCase.verifyEqual(holder.unknownFields_, uint8([16 9]));
            testCase.verifyEqual(reservedname.Holder.encode(holder), bytes);
            testCase.verifyEqual(reservedname.Holder.toJson(holder), "{""unknownFields"":""text""}");
        end

        function fileWithoutMessagesGetsEmptyRegistry(testCase)
            import matlab.unittest.fixtures.PathFixture
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            outputFolder = fullfile(folder, "out");
            % A file may hold only enums, or no type at all.
            writelines(["syntax = ""proto3"";"; "package onlyenum;"; "enum Kind { KIND_UNSPECIFIED = 0; }"], ...
                fullfile(folder, "onlyenum.proto"));
            writelines(["syntax = ""proto3"";"; "package notypes;"], fullfile(folder, "notypes.proto"));

            protogen.generate(fullfile(folder, "onlyenum.proto"), OutputFolder=outputFolder, Protoc=testCase.Protoc);
            written = protogen.generate(fullfile(folder, "notypes.proto"), OutputFolder=outputFolder, ...
                Protoc=testCase.Protoc);
            testCase.applyFixture(PathFixture(outputFolder));

            testCase.verifyEqual(onlyenum.Kind.toName(int32(0)), "KIND_UNSPECIFIED");
            testCase.verifyEqual(numEntries(onlyenum.runtime.typeRegistry()), 0);
            testCase.verifyTrue(all(startsWith(written, fullfile(outputFolder, "+notypes", "+runtime"))));
            testCase.verifyEqual(numEntries(notypes.runtime.typeRegistry()), 0);
        end

        function textsOfSchemaAreEscaped(testCase)
            % A schema may hold any text as JSON name or default value. A
            % quote or a line break in it must not end the string literal or
            % the comment of the generated code that holds it.
            info = demo.escapes.Escapes.schema();
            source = readlines(which("demo.escapes.Escapes"));

            testCase.verifyEqual([info.fields.jsonName], ...
                ["separator", "say ""hi""", "line" + newline + "break", "finish"]);
            message = demo.escapes.Escapes.fromJson("{""say \""hi\"""": 1, ""line\nbreak"": 2}");
            testCase.verifyEqual([message.quoted, message.broken], int32([1, 2]));
            testCase.verifyTrue(any(contains(source, "schema default one\ntwo)")));
        end

        function generatedCodeHasNoCodeIssues(testCase)
            % The Code Analyzer applies the rules of the project only to
            % files below the folder that holds resources, which a temporary
            % folder is not. A copy next to the generated code makes them
            % apply. Releases before R2025a do not know all of the rules.
            workFolder = fileparts(testCase.OutputFolder);
            if ~isMATLABReleaseOlderThan("R2025a")
                mkdir(fullfile(workFolder, "resources"));
                copyfile(fullfile(fileparts(testCase.TestsFolder), "resources", "codeAnalyzerConfiguration.json"), ...
                    fullfile(workFolder, "resources"));
                % A file that breaks a rule of the project shows that they apply.
                mkdir(fullfile(workFolder, "probe"));
                writelines(["function y = probe(x)"; "    i = x + 1;"; "    y = i;"; "end"], ...
                    fullfile(workFolder, "probe", "probe.m"));
                probeIssues = codeIssues(fullfile(workFolder, "probe"));
                testCase.assertTrue(ismember("NoImaginaryUnitVars", probeIssues.Issues.CheckID), ...
                    "The Code Analyzer configuration of the project does not apply to the generated code.");
            end

            issues = codeIssues(testCase.OutputFolder);

            testCase.verifyEmpty(issues.Issues, formattedDisplayText(issues.Issues));
            % A schema with a single message, like the example of the README,
            % gets a registry with one entry, which needs no brackets.
            singleFolder = fullfile(workFolder, "single");
            protogen.generate(fullfile(testCase.TestsFolder, "protos", "escapes.proto"), ...
                OutputFolder=singleFolder, Protoc=testCase.Protoc);
            singleIssues = codeIssues(singleFolder);
            testCase.verifyEmpty(singleIssues.Issues, formattedDisplayText(singleIssues.Issues));
        end

        function pluginReturnsWhatGenerateWrites(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            requestFile = testCase.pluginRequest(folder, "runtime_namespace=demo.runtime");
            responseFile = fullfile(folder, "response.binpb");

            protogen.plugin(requestFile, responseFile);

            [names, contents, message] = testCase.pluginResponse(responseFile);
            testCase.verifyEqual(message, "");
            testCase.verifyEqual(sort(names), testCase.generatedNames(testCase.OutputFolder));
            for idxFile = 1:numel(names)
                expected = protogen.internal.readBytes(fullfile(testCase.OutputFolder, names(idxFile)));
                testCase.verifyEqual(contents{idxFile}, expected, names(idxFile) + " differs.");
            end
        end

        function pluginReportsErrorsToProtoc(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            requestFile = testCase.pluginRequest(folder, "namespace=demo,color=blue");
            responseFile = fullfile(folder, "response.binpb");

            protogen.plugin(requestFile, responseFile);

            [names, ~, message] = testCase.pluginResponse(responseFile);
            testCase.verifySubstring(message, "color");
            testCase.verifyEmpty(names);
            % An option without a value is not ignored either.
            requestFile = testCase.pluginRequest(folder, "namespace");
            protogen.plugin(requestFile, responseFile);
            [names, ~, message] = testCase.pluginResponse(responseFile);
            testCase.verifySubstring(message, "key=value");
            testCase.verifyEmpty(names);
        end

        function protocRunsPlugin(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % Runs the script that protoc starts, which starts a second MATLAB.
            % On a runner of GitHub Actions, the actions license only the MATLAB
            % that they start themselves; a second one needs a batch licensing
            % token and matlab-batch.
            hasToken = string(getenv("MLM_LICENSE_TOKEN")) ~= "";
            testCase.assumeFalse(string(getenv("GITHUB_ACTIONS")) == "true" && ~hasToken, ...
                "A second MATLAB has no license on this runner without a batch licensing token.");
            script = fullfile(fileparts(testCase.TestsFolder), "toolbox", "bin", "protoc-gen-matlab");
            if ispc
                script = script + ".cmd";
            end
            if string(getenv("PROTOGEN_MATLAB")) == ""
                command = fullfile(matlabroot, "bin", "matlab");
                if hasToken
                    command = "matlab-batch";
                end
                setenv("PROTOGEN_MATLAB", command);
                testCase.addTeardown(@setenv, "PROTOGEN_MATLAB", "");
            end
            outputFolder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            quote = @protogen.internal.shellQuote;
            command = join([quote(testCase.Protoc), "--plugin=protoc-gen-matlab=" + quote(script), ...
                "--matlab_out=" + quote(outputFolder), "--matlab_opt=runtime_namespace=demo.runtime", ...
                "--proto_path=" + quote(fullfile(testCase.TestsFolder, "protos")), ...
                quote(testCase.ProtoFiles)], " ");

            [status, output] = system(command);

            testCase.assertEqual(status, 0, output);
            names = testCase.generatedNames(outputFolder);
            testCase.verifyEqual(names, testCase.generatedNames(testCase.OutputFolder));
            for name = names'
                testCase.verifyEqual(readlines(fullfile(outputFolder, name)), ...
                    readlines(fullfile(testCase.OutputFolder, name)), name + " differs.");
            end
        end

        function bootstrapReaderYieldsDescriptorClasses(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % The reader written by hand takes over when the descriptor
            % classes are missing. Nothing else calls it, so it is compared
            % here: read with it, descriptor.proto must give the same classes.
            madeWith = strip(readlines(fullfile(testCase.TestsFolder, "reference", "descriptor-protoc.txt")));
            testCase.assumeEqual(testCase.ProtocVersion, madeWith(1), ...
                "The descriptor classes were generated with " + madeWith(1) + ".");
            descriptorFile = fullfile(testCase.applyFixture(TemporaryFolderFixture).Folder, "descriptor.binpb");
            testCase.writeDescriptorSet(descriptorFile, "google/protobuf/descriptor.proto");
            toolboxFolder = fullfile(fileparts(testCase.TestsFolder), "toolbox");

            fileSet = protogen.internal.bootstrapDescriptorSet(protogen.internal.readBytes(descriptorFile));
            types = protogen.internal.collectTypes(fileSet.file, "protogen.descriptor", "google.protobuf");

            testCase.verifyNotEmpty(types);
            for idxType = 1:numel(types)
                type = types(idxType);
                if type.kind == "message"
                    lines = protogen.internal.emitMessage(type, types, "protogen.runtime");
                else
                    lines = protogen.internal.emitEnum(type);
                end
                % A nested type is in the folder of the namespace of its message.
                % readlines returns a last empty element for the final line break.
                expected = readlines(fullfile(toolboxFolder, join("+" + split(type.namespace, "."), filesep), ...
                    type.shortName + ".m"));
                testCase.verifyEqual(lines, expected(1:end - 1), type.className + " differs.");
            end
        end

        function descriptorClassesAreUpToDate(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            % The generator reads schemas with classes that it generated
            % itself. Generating them again must not change them. The
            % descriptor.proto differs between versions of protoc, so the
            % comparison needs the version that the classes were made with.
            madeWith = strip(readlines(fullfile(testCase.TestsFolder, "reference", "descriptor-protoc.txt")));
            testCase.assumeEqual(testCase.ProtocVersion, madeWith(1), ...
                "The descriptor classes were generated with " + madeWith(1) + ".");
            outputFolder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            toolboxFolder = fullfile(fileparts(testCase.TestsFolder), "toolbox");

            files = protogen.generate("google/protobuf/descriptor.proto", OutputFolder=outputFolder, ...
                Namespace="protogen.descriptor", RuntimeNamespace="protogen.runtime", Protoc=testCase.Protoc);

            testCase.verifyNotEmpty(files);
            for file = files'
                name = extractAfter(file, strlength(outputFolder) + 1);
                testCase.verifyEqual(readlines(file), readlines(fullfile(toolboxFolder, name)), ...
                    name + " is outdated. Generate the descriptor classes again, see README.");
            end
            % A class that is not generated any more, e.g. after a type was
            % renamed, must not stay behind.
            subfolder = fullfile("+protogen", "+descriptor");
            testCase.verifyEqual(testCase.generatedNames(fullfile(toolboxFolder, subfolder)), ...
                testCase.generatedNames(fullfile(outputFolder, subfolder)), ...
                "The folder of the descriptor classes holds other files than the generator writes.");
        end
    end

    methods (Access = private)
        function assumeGenerated(testCase, className)
            %ASSUMEGENERATED  Skip the test if protoc was too old for the schema of a class.
            testCase.assumeNotEmpty(which(className), ...
                className + " was not generated, because " + testCase.ProtocVersion + " does not know its edition.");
        end

        function bytes = referenceBytes(testCase, name)
            %REFERENCEBYTES  Binary encoding of a reference message.
            bytes = protogen.internal.readBytes(fullfile(testCase.TestsFolder, "reference", name + ".binpb"));
        end

        function writeDescriptorSet(testCase, descriptorFile, protoFiles)
            %WRITEDESCRIPTORSET  Let protoc write the descriptor set of proto files of the tests.
            %   PROTOFILES are names in tests/protos or full names of files in it.
            quote = @protogen.internal.shellQuote;
            command = join([quote(testCase.Protoc), "--include_imports", ...
                "--descriptor_set_out=" + quote(descriptorFile), ...
                "--proto_path=" + quote(fullfile(testCase.TestsFolder, "protos")), quote(protoFiles)], " ");
            [status, output] = system(command);
            testCase.assertEqual(status, 0, output);
        end

        function descriptorFile = modernDescriptorSet(testCase, folder, edition)
            %MODERNDESCRIPTORSET  Descriptor set of modern.proto with another edition.
            %   Writes the file into FOLDER and returns its name.
            descriptorFile = testCase.editedDescriptorSet(folder, @setEdition);

            function fileSet = setEdition(fileSet)
                fileSet.file(end).edition = int32(edition);
            end
        end

        function descriptorFile = editedDescriptorSet(testCase, folder, edit)
            %EDITEDDESCRIPTORSET  Descriptor set of modern.proto after a change.
            %   EDIT is a function that takes and returns the decoded
            %   FileDescriptorSet. Writes the file into FOLDER and returns its name.
            descriptorFile = fullfile(folder, "modern.binpb");
            testCase.writeDescriptorSet(descriptorFile, "modern.proto");

            fileSet = edit(protogen.descriptor.FileDescriptorSet.decode(protogen.internal.readBytes(descriptorFile)));
            protogen.internal.writeBytes(descriptorFile, protogen.descriptor.FileDescriptorSet.encode(fileSet));
        end

        function requestFile = pluginRequest(testCase, folder, parameter)
            %PLUGINREQUEST  CodeGeneratorRequest of protoc for the proto files of the tests.
            %   Writes the file into FOLDER and returns its name. The request is
            %   built from a descriptor set: it holds the same proto files, but
            %   as field 15 instead of field 1, their names as field 1 and
            %   PARAMETER as field 2.
            descriptorFile = fullfile(folder, "request-files.binpb");
            testCase.writeDescriptorSet(descriptorFile, testCase.ProtoFiles);

            descriptorSet = protogen.internal.readBytes(descriptorFile);
            [~, ~, idxStarts, idxEnds] = protogen.runtime.splitFields(descriptorSet);
            parts = cell(1, numel(idxStarts));
            for idxPart = 1:numel(idxStarts)
                parts{idxPart} = protogen.runtime.writeDelimited(uint8(122), ...
                    descriptorSet(idxStarts(idxPart):idxEnds(idxPart)));
            end
            % Field 1, file_to_generate, holds the names as protoc was given them.
            [~, names, extensions] = fileparts(testCase.ProtoFiles);
            request = [protogen.runtime.writeRepeated(uint8(10), names + extensions, "string"), ...
                protogen.runtime.writeScalar(uint8(18), parameter, "string"), parts{:}];
            requestFile = fullfile(folder, "request.binpb");
            protogen.internal.writeBytes(requestFile, request);
        end

        function text = referenceJson(testCase, name)
            %REFERENCEJSON  JSON text of a reference message.
            file = fullfile(testCase.TestsFolder, "reference", name + ".json");
            text = join(readlines(file, Encoding="UTF-8"), newline);
        end
    end

    methods (Static, Access = private)
        function nested = nestedMessages(nLevels)
            %NESTEDMESSAGES  Chain of NLEVELS messages of the type AllTypes.Nested, each a child of the one before.
            arguments
                nLevels (1,1) double {mustBeInteger, mustBePositive}
            end

            nested = demo.alltypes.AllTypes.Nested.new();
            nested.id = int32(nLevels);
            for idxLevel = nLevels - 1:-1:1
                outer = demo.alltypes.AllTypes.Nested.new();
                outer.id = int32(idxLevel);
                outer.children = nested;
                nested = outer;
            end
        end

        function message = errorMessage(action)
            %ERRORMESSAGE  Text of the error that a function throws, "" if it throws none.
            arguments
                action (1,1) function_handle
            end

            message = "";
            try
                action();
            catch exception
                message = string(exception.message);
            end
        end

        function number = fuzzSetting(name, default)
            %FUZZSETTING  Seed or number of inputs of the fuzzing.
            %   The environment variable NAME replaces DEFAULT, for a longer run
            %   or for other random inputs than those of every build. A text
            %   that is no whole number from 1 to 2^32-1, the largest seed of
            %   RandStream, is an error: a run with other inputs than intended
            %   would go unnoticed.
            arguments
                name (1,1) string
                default (1,1) double {mustBeInteger, mustBePositive}
            end

            text = string(getenv(name));
            if text == ""
                number = default;
                return
            end
            number = str2double(text);
            if isempty(regexp(text, "^[0-9]+$", "once")) || number < 1 || number > 2^32 - 1
                error("GeneratorTest:fuzzSetting:invalid", ...
                    "%s must be a whole number from 1 to 2^32-1, not ""%s"".", name, text);
            end
        end

        function [names, contents, message] = pluginResponse(responseFile)
            %PLUGINRESPONSE  Files and error text of a CodeGeneratorResponse.
            %   NAMES is a string column, CONTENTS a cell column of uint8 rows
            %   and MESSAGE the error text, "" if there is none.
            response = protogen.internal.readBytes(responseFile);
            [numbers, ~, idxStarts, idxEnds] = protogen.runtime.splitFields(response);
            message = "";
            idxError = find(numbers == 1, 1);
            if ~isempty(idxError)
                message = string(native2unicode(response(idxStarts(idxError):idxEnds(idxError)), "UTF-8"));
            end
            idxFiles = find(numbers == 15);
            names = strings(numel(idxFiles), 1);
            contents = cell(numel(idxFiles), 1);
            for idxFile = 1:numel(idxFiles)
                file = response(idxStarts(idxFiles(idxFile)):idxEnds(idxFiles(idxFile)));
                [fileNumbers, ~, idxFileStarts, idxFileEnds] = protogen.runtime.splitFields(file);
                idxName = find(fileNumbers == 1, 1);
                idxContent = find(fileNumbers == 15, 1);
                names(idxFile) = native2unicode(file(idxFileStarts(idxName):idxFileEnds(idxName)), "UTF-8");
                contents{idxFile} = file(idxFileStarts(idxContent):idxFileEnds(idxContent));
            end
        end

        function names = namesInDecodeAndEncode(folder)
            %NAMESINDECODEANDENCODE  Variables and imported functions of decode and encode in generated classes.
            %   Returns the names in the classes below FOLDER as string row.
            listing = dir(fullfile(folder, "**", "*.m"));
            listing = listing(~contains({listing.folder}, "+runtime"));
            code = strings(numel(listing), 1);
            for idxFile = 1:numel(listing)
                text = join(readlines(fullfile(listing(idxFile).folder, listing(idxFile).name)), newline);
                sections = split(text, "        function ");
                code(idxFile) = join([""; sections(startsWith(sections, ["message = decode(", "bytes = encode("]))], newline);
            end
            code = join(code, newline);
            % What is assigned, also an element or a field of it; the variable
            % of a loop; what is imported; an input in the arguments block.
            names = regexp(code, "^ *(?:for )?(\w+)(?:[\.\(\{][^=\n]*)? = |^ *import [\w.]+\.(\w+)$|^ *(\w+) \([1:],[1:]\) ", ...
                "tokens", "lineanchors");
            % [numbers, wireTypes] = splitFields(bytes) sets several variables.
            several = regexp(code, "^ *\[([\w, ]+)\] = ", "tokens", "lineanchors");
            names = unique([[names{:}], split(join([several{:}], ", "), ", ")']);
            names = names(names ~= "");
        end

        function names = generatedNames(folder)
            %GENERATEDNAMES  Sorted names of the MATLAB files below a folder.
            %   The names are relative to FOLDER and use forward slashes.
            listing = dir(fullfile(folder, "**", "*.m"));
            names = strings(numel(listing), 1);
            for idxFile = 1:numel(listing)
                names(idxFile) = fullfile(listing(idxFile).folder, listing(idxFile).name);
            end
            names = sort(replace(extractAfter(names, strlength(folder) + 1), filesep, "/"));
        end
    end
end
