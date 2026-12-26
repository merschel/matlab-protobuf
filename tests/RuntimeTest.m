classdef RuntimeTest < matlab.unittest.TestCase
    %RUNTIMETEST  Tests of the runtime functions that the generated code calls.
    %
    %   The expected bytes are taken from the encoding guide of protocol
    %   buffers (https://protobuf.dev/programming-guides/encoding/).
    %
    %   All comparisons are exact, because the binary encoding is lossless.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    properties (TestParameter)
        % Field types with values at the limits of their range.
        NumericCase = struct( ...
            "int32", struct("Type", "int32", "Values", [int32(0); -1; 1; intmin("int32"); intmax("int32")]), ...
            "int64", struct("Type", "int64", "Values", [int64(0); -1; 1; intmin("int64"); intmax("int64")]), ...
            "uint32", struct("Type", "uint32", "Values", [uint32(0); 1; intmax("uint32")]), ...
            "uint64", struct("Type", "uint64", "Values", [uint64(0); 1; intmax("uint64")]), ...
            "sint32", struct("Type", "sint32", "Values", [int32(0); -1; 1; intmin("int32"); intmax("int32")]), ...
            "sint64", struct("Type", "sint64", "Values", [int64(0); -1; 1; intmin("int64"); intmax("int64")]), ...
            "bool", struct("Type", "bool", "Values", [true; false; true]), ...
            "enum", struct("Type", "enum", "Values", int32([0; 5; -1])), ...
            "fixed32", struct("Type", "fixed32", "Values", [uint32(0); intmax("uint32")]), ...
            "fixed64", struct("Type", "fixed64", "Values", [uint64(0); intmax("uint64")]), ...
            "sfixed32", struct("Type", "sfixed32", "Values", [intmin("int32"); intmax("int32")]), ...
            "sfixed64", struct("Type", "sfixed64", "Values", [intmin("int64"); intmax("int64")]), ...
            "float", struct("Type", "float", "Values", single([0; -1.5; pi; Inf; realmax("single")])), ...
            "double", struct("Type", "double", "Values", [0; -1.5; pi; -Inf; realmax; realmin]))
    end

    methods (TestClassSetup)
        function addToolboxToPath(testCase)
            import matlab.unittest.fixtures.PathFixture
            projectFolder = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(PathFixture(fullfile(projectFolder, "toolbox")));
        end
    end

    methods (Test)
        function encodesVarintsOfEncodingGuide(testCase)
            testCase.verifyEqual(protogen.runtime.encodeVarints(uint64(1)), uint8(1));
            testCase.verifyEqual(protogen.runtime.encodeVarints(uint64(150)), uint8([150 1]));
            testCase.verifyEqual(protogen.runtime.encodeVarints(uint64(300)), uint8([172 2]));
            testCase.verifyEqual(protogen.runtime.encodeVarints(intmax("uint64")), uint8([255 * ones(1, 9), 1]));
        end

        function varintsOfEveryLengthSurviveRoundTrip(testCase)
            % The limits of every length of 1 to 10 bytes, in one sequence.
            exponents = 7 * (1:9);
            numbers = [uint64(0), bitshift(uint64(1), exponents) - 1, bitshift(uint64(1), exponents), ...
                intmax("uint64")];

            bytes = protogen.runtime.encodeVarints(numbers);

            testCase.verifyNumElements(bytes, 1 + sum(1:9) + sum(2:10) + 10);
            testCase.verifyEqual(protogen.runtime.decodeVarints(bytes), numbers');
        end

        function emptyInputYieldsEmptyOutput(testCase)
            testCase.verifyEqual(protogen.runtime.encodeVarints(zeros(1, 0, "uint64")), zeros(1, 0, "uint8"));
            testCase.verifyEqual(protogen.runtime.decodeVarints(zeros(1, 0, "uint8")), zeros(0, 1, "uint64"));
            testCase.verifyEqual(protogen.runtime.decodeValues(zeros(1, 0, "uint8"), "sint64"), zeros(0, 1, "int64"));
            testCase.verifyEqual(protogen.runtime.decodeValues(zeros(1, 0, "uint8"), "double"), zeros(0, 1));
            testCase.verifyEqual(protogen.runtime.encodeZigzag(zeros(0, 1, "int64")), zeros(0, 1, "uint64"));
            testCase.verifyEqual(protogen.runtime.gatherBytes(uint8(1:3), zeros(0, 1), zeros(0, 1)), zeros(1, 0, "uint8"));
            % No entries leave the dictionary as it is, also one without a type yet.
            map = protogen.runtime.mapFromEntries(dictionary, struct("key", cell(0, 1), "value", cell(0, 1)), []);
            testCase.verifyFalse(isConfigured(map));
            % The generator's own runtime lists no messages, see emitRegistry.
            testCase.verifyEqual(numEntries(protogen.runtime.typeRegistry()), 0);
        end

        function zigzagFollowsEncodingGuide(testCase)
            numbers = [int64(0), -1, 1, -2, 2147483647, -2147483648, intmax("int64"), intmin("int64")];
            expected = [uint64(0), 1, 2, 3, 4294967294, 4294967295, intmax("uint64") - 1, intmax("uint64")];

            encoded = protogen.runtime.encodeZigzag(numbers);

            testCase.verifyEqual(encoded, expected);
            testCase.verifyEqual(protogen.runtime.decodeZigzag(encoded), numbers);
        end

        function numericValuesSurviveRoundTrip(testCase, NumericCase) %#ok<naming.variable.casing> must match the name of the TestParameter property
            bytes = protogen.runtime.encodeValues(NumericCase.Values, NumericCase.Type);

            testCase.verifyEqual(protogen.runtime.decodeValues(bytes, NumericCase.Type), NumericCase.Values);
        end

        function negativeInt32TakesTenBytes(testCase)
            % Negative int32 values are sign-extended to 64 bits.
            bytes = protogen.runtime.encodeValues(int32(-1), "int32");

            testCase.verifyEqual(bytes, uint8([255 * ones(1, 9), 1]));
        end

        function splitsFieldsOfAllWireTypes(testCase)
            bytes = [ ...
                protogen.runtime.writeScalar(uint8(8), 150, "int32"), ...
                protogen.runtime.writeScalar(uint8(18), "testing", "string"), ...
                protogen.runtime.writeScalar(uint8(25), 1.5, "double"), ...
                protogen.runtime.writeScalar(uint8(37), single(2), "float"), ...
                protogen.runtime.writeDelimited(uint8(42), zeros(1, 0, "uint8"))];

            [numbers, wireTypes, idxStarts, idxEnds] = protogen.runtime.splitFields(bytes);

            testCase.verifyEqual(numbers, [1; 2; 3; 4; 5]);
            testCase.verifyEqual(wireTypes, [0; 2; 1; 5; 2]);
            % The empty payload of field 5 would start behind the last byte.
            testCase.verifyEqual(idxStarts, [2; 6; 14; 23; 29]);
            testCase.verifyEqual(idxEnds, [3; 12; 21; 26; 28]);
            % The example of the encoding guide: field 2 holds "testing".
            testCase.verifyEqual(bytes(4:12), uint8([18 7 116 101 115 116 105 110 103]));
        end

        function splitFieldsHandlesManyFields(testCase)
            nFields = 5000;
            bytes = protogen.runtime.writeUnpacked(uint8(8), (1:nFields)', "uint32");

            [numbers, ~, idxStarts, idxEnds] = protogen.runtime.splitFields(bytes);

            testCase.verifyEqual(numbers, ones(nFields, 1));
            decoded = protogen.runtime.readRepeated(bytes, idxStarts, idxEnds, zeros(nFields, 1), "uint32");
            testCase.verifyEqual(decoded, uint32(1:nFields)');
        end

        function malformedInputIsRejected(testCase)
            splitFields = @protogen.runtime.splitFields;

            testCase.verifyError(@() splitFields(uint8(8)), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([10 5 1])), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([0 1])), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([11 1])), "protobuf:wire:malformed");
            testCase.verifyError(@() protogen.runtime.decodeVarints(uint8([1 128])), "protobuf:wire:malformed");
            testCase.verifyError(@() protogen.runtime.decodeValues(uint8([1 2 3]), "fixed32"), ...
                "protobuf:wire:malformed");
            % Two packed occurrences that are only whole when read as one stream:
            % a varint that ends in the next one, and 3 + 5 bytes of fixed32.
            readRepeated = @protogen.runtime.readRepeated;
            testCase.verifyError(@() readRepeated(uint8([128 1]), [1; 2], [1; 2], [2; 2], "int32"), ...
                "protobuf:wire:malformed");
            testCase.verifyError(@() readRepeated(uint8(1:8), [1; 4], [3; 8], [2; 2], "fixed32"), ...
                "protobuf:wire:malformed");
            testCase.verifyEqual(readRepeated(uint8(1:8), [1; 5], [4; 8], [2; 5], "fixed32"), ...
                typecast(uint8(1:8), "uint32")');
        end

        function invalidTagsAreRejected(testCase)
            splitFields = @protogen.runtime.splitFields;
            % An end tag without its group, a group that the end tag of
            % another one closes, and the wire types 6 and 7, which do not exist.
            testCase.verifyError(@() splitFields(uint8(12)), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([11 20])), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([14 0])), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([15 0])), "protobuf:wire:malformed");
            % A varint ends after 10 bytes at the latest, as tag and as value.
            tooLong = uint8([128 * ones(1, 10), 1]);
            testCase.verifyError(@() splitFields(tooLong), "protobuf:wire:malformed");
            testCase.verifyError(@() protogen.runtime.decodeVarints(tooLong), "protobuf:wire:malformed");
            % A tag has 32 bits and thus at most 5 bytes. One that is padded
            % to more bytes, here field 1 in 9 bytes, is rejected although its
            % value is valid; padded to 5 bytes, it is read.
            paddedTag = @(nBytes) uint8([136, 128 * ones(1, nBytes - 2), 0, 7]);
            testCase.verifyError(@() splitFields(paddedTag(9)), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(paddedTag(6)), "protobuf:wire:malformed");
            testCase.verifyEqual(splitFields(paddedTag(5)), 1);
            testCase.verifyEqual(protogen.runtime.decodeVarints(uint8([255 * ones(1, 9), 1])), intmax("uint64"));
        end

        function unknownFieldTypeIsReported(testCase)
            % A field type that does not exist is a bug of the caller, not of
            % the input, hence an identifier of its own.
            unknownType = "protobuf:runtime:unknownType";

            testCase.verifyError(@() protogen.runtime.decodeValues(uint8(1), "nope"), unknownType);
            testCase.verifyError(@() protogen.runtime.encodeValues(1, "nope"), unknownType);
            testCase.verifyError(@() protogen.runtime.wireTypeOf("nope"), unknownType);
            testCase.verifyError(@() protogen.runtime.jsonScalarText(1, "nope", ""), unknownType);
            testCase.verifyError(@() protogen.runtime.jsonScalarValue('1', "nope", ""), unknownType);
        end

        function malformedJsonIsRejected(testCase)
            % One text for every check of the parser: nothing at all, text
            % behind the value, a value that starts with a separator, brackets
            % of two kinds, members without colon, key or comma, and elements
            % without comma or value.
            texts = ["", "  ", "1 2", "{} {}", ":", "{""a"":}", "{]", "[}", "{""a"" 1}", "{1: 2}", ...
                "{""a"": 1,}", "{""a"": 1 ""b"": 2}", "{""a"": 1 ""b"": 2, ""c"": 3}", "[{} {}]", "[{} {}, {}]", ...
                "[{},]", "[""a"" ""b""]", "tru", "{a: 1}"];

            for text = texts
                testCase.verifyError(@() protogen.runtime.jsonParse(text), "protobuf:json:malformed", ...
                    "<" + text + "> was accepted.");
            end
        end

        function nullValueIsWrittenAsNull(testCase)
            % google.protobuf.NullValue has one JSON form, whatever its number
            % is; the class of the enum is not needed for it.
            texts = protogen.runtime.jsonScalarText(int32([0; 0]), "enum", "", "google.protobuf.NullValue");

            testCase.verifyEqual(texts, ["null"; "null"]);
        end

        function numberArrayRejectsTrailingComma(testCase)
            jsonParse = @protogen.runtime.jsonParse;

            testCase.verifyEqual(jsonParse("[1, 2]"), struct("numbers", '1, 2'));
            testCase.verifyError(@() jsonParse("[1,]"), "protobuf:json:malformed");
            testCase.verifyError(@() jsonParse("[1, 2,]"), "protobuf:json:malformed");
            % An empty text is not a number that silently becomes NaN.
            testCase.verifyError(@() protogen.runtime.jsonScalarValue('', "double", ""), "protobuf:json:invalidValue");
        end

        function numberListIsCheckedLikeSingleNumbers(testCase)
            jsonNumbers = @protogen.runtime.jsonNumbers;

            testCase.verifyEqual(jsonNumbers('1, -2 ,3', "sint32"), int32([1; -2; 3]));
            testCase.verifyEqual(jsonNumbers('7,18446744073709551615', "uint64"), [uint64(7); intmax("uint64")]);
            testCase.verifyEqual(jsonNumbers('0,5', "uint64"), uint64([0; 5]));
            testCase.verifyEqual(jsonNumbers('1e+2, -0.5', "float"), single([100; -0.5]));
            % sscanf alone would read these as -5 with the bits of uint64, 2, 1, 7 and Inf.
            testCase.verifyError(@() jsonNumbers('-5', "uint64"), "protobuf:json:invalidValue");
            testCase.verifyError(@() jsonNumbers('1,2x', "int32"), "protobuf:json:invalidValue");
            testCase.verifyError(@() jsonNumbers('1-2', "int32"), "protobuf:json:invalidValue");
            testCase.verifyError(@() jsonNumbers('+7', "int64"), "protobuf:json:invalidValue");
            testCase.verifyError(@() jsonNumbers('1e40', "float"), "protobuf:json:invalidValue");
        end

        function largestFloatIsRead(testCase)
            % Other libraries shorten the largest float; as a double, each of
            % these texts is a bit larger than realmax("single").
            notations = ["3.4028235e+38", "3.4028235E38", "3.40282347e+38"];

            for notation = notations
                testCase.verifyEqual(protogen.runtime.jsonScalarValue(char(notation), "float", ""), ...
                    realmax("single"), notation);
                testCase.verifyEqual(protogen.runtime.jsonScalarValue(notation, "float", ""), ...
                    realmax("single"), notation);
            end
            testCase.verifyEqual(protogen.runtime.jsonNumbers(char(join(notations, ",")), "float"), ...
                repmat(realmax("single"), 3, 1));
            testCase.verifyEqual(protogen.runtime.jsonNumbers('-3.4028235e38', "float"), -realmax("single"));
            testCase.verifyError(@() protogen.runtime.jsonScalarValue('3.5e38', "float", ""), "protobuf:json:invalidValue");
            testCase.verifyError(@() protogen.runtime.jsonNumbers('1, 3.5e38', "float"), "protobuf:json:invalidValue");
        end

        function numberBeyondDoubleIsRejected(testCase)
            jsonScalarValue = @protogen.runtime.jsonScalarValue;
            jsonNumbers = @protogen.runtime.jsonNumbers;
            % MATLAB reads such a number as infinity, which JSON only spells "Infinity".
            for type = ["double", "float"]
                testCase.verifyError(@() jsonScalarValue('1.89769e+308', type, ""), "protobuf:json:invalidValue");
                testCase.verifyError(@() jsonScalarValue('-1e400', type, ""), "protobuf:json:invalidValue");
                testCase.verifyError(@() jsonScalarValue("1e400", type, ""), "protobuf:json:invalidValue");
                testCase.verifyError(@() jsonNumbers('1, 1e400', type), "protobuf:json:invalidValue");
            end
            testCase.verifyEqual(jsonScalarValue('1.7976931348623157e308', "double", ""), realmax);
            testCase.verifyEqual(jsonNumbers('-1.7976931348623157e308, 0', "double"), [-realmax; 0]);
            testCase.verifyEqual(jsonScalarValue("-Infinity", "double", ""), -Inf);
        end

        function halfSurrogatePairIsRejected(testCase)
            jsonParse = @protogen.runtime.jsonParse;
            % A \u escape of a character beyond U+FFFF takes two escapes, a high
            % and a low surrogate. One of them alone, or the two in the wrong
            % order, is no character.
            for text = ["""\uD800""", """\uDC00""", """\uDE01\uD83D""", """a\uD83Db""", """\uD83D\uD83D\uDE01"""]
                testCase.verifyError(@() jsonParse(text), "protobuf:json:malformed", text + " was accepted.");
            end
            testCase.verifyEqual(jsonParse("""\uD83D\uDE01"""), string(char([55357 56833])));
            % An escaped backslash in front of the letter u starts no escape.
            testCase.verifyEqual(jsonParse("""\\uD800"""), "\uD800");
        end

        function unclosedStringDoesNotStallParser(testCase)
            % A string without closing quote that holds many escaped quotes
            % took quadratic time: minutes for a text of this size.
            unclosed = """" + string(repmat('\"', 1, 1e5));

            testCase.verifyError(@() protogen.runtime.jsonParse(unclosed), "protobuf:json:malformed");
            testCase.verifyError(@() protogen.runtime.jsonParse(unclosed + "\"), "protobuf:json:malformed");
            testCase.verifyEqual(protogen.runtime.jsonParse(unclosed + """"), string(repmat('"', 1, 1e5)));
        end

        function nestingAndFieldNumbersAreLimited(testCase)
            splitFields = @protogen.runtime.splitFields;
            groups = @(nLevels) [repmat(uint8(11), 1, nLevels), repmat(uint8(12), 1, nLevels)];
            arrays = @(nLevels) string([repmat('[', 1, nLevels), repmat(']', 1, nLevels)]);

            testCase.verifyEqual(splitFields(groups(100)), 1);
            testCase.verifyError(@() splitFields(groups(101)), "protobuf:wire:malformed");
            testCase.verifyEqual(protogen.runtime.jsonParse(arrays(1)), cell(0, 1));
            testCase.verifyClass(protogen.runtime.jsonParse(arrays(100)), "cell");
            testCase.verifyError(@() protogen.runtime.jsonParse(arrays(101)), "protobuf:json:malformed");
            % An array that is the value of a member does not count, so that
            % the limit applies to messages, also in repeated fields.
            members = @(nLevels) string([repmat('{"a":[', 1, nLevels), repmat(']}', 1, nLevels)]);
            testCase.verifyClass(protogen.runtime.jsonParse(members(100)), "struct");
            testCase.verifyError(@() protogen.runtime.jsonParse(members(101)), "protobuf:json:malformed");
            % 536870911 is the largest field number; the next one and a tag
            % beyond 2^53, which a double cannot hold, are rejected.
            testCase.verifyEqual(splitFields(uint8([248 255 255 255 15 1])), 536870911);
            testCase.verifyError(@() splitFields(uint8([128 128 128 128 16 1])), "protobuf:wire:malformed");
            testCase.verifyError(@() splitFields(uint8([138 128 128 128 128 128 128 128 128 1 0])), ...
                "protobuf:wire:malformed");
        end

        function unpackedValuesGetOneTagEach(testCase)
            writeUnpacked = @protogen.runtime.writeUnpacked;
            writeScalar = @protogen.runtime.writeScalar;
            % The tag of field 33 takes two bytes; the varints take 1, 2, 10 and 1 bytes.
            tag = uint8([136 2]);
            numbers = int32([1; 300; -1; 0]);
            oneByOne = @(type) [writeScalar(tag, numbers(1), type), writeScalar(tag, numbers(2), type), ...
                writeScalar(tag, numbers(3), type), writeScalar(tag, numbers(4), type)];

            testCase.verifyEqual(writeUnpacked(tag, numbers, "int32"), oneByOne("int32"));
            testCase.verifyEqual(writeUnpacked(tag, numbers, "sint64"), oneByOne("sint64"));
            testCase.verifyEqual(writeUnpacked(tag, numbers, "sfixed32"), oneByOne("sfixed32"));
            testCase.verifyEqual(writeUnpacked(tag, numbers, "double"), oneByOne("double"));
            testCase.verifyEqual(writeUnpacked(tag, zeros(0, 1, "int32"), "int32"), zeros(1, 0, "uint8"));
            % writeRepeated is the counterpart of readRepeated for every type.
            testCase.verifyEqual(protogen.runtime.writeRepeated(tag, numbers, "int32"), oneByOne("int32"));
            testCase.verifyEqual(protogen.runtime.writeRepeated(uint8(10), ["a", "bc"], "string"), ...
                uint8([10 1 97 10 2 98 99]));
            % Elements of the type bytes come in a cell; one of them may come alone.
            testCase.verifyEqual(protogen.runtime.writeRepeated(uint8(10), {uint8([1 2]); uint8(3)}, "bytes"), ...
                uint8([10 2 1 2 10 1 3]));
            testCase.verifyEqual(protogen.runtime.writeRepeated(uint8(10), uint8([1 2]), "bytes"), uint8([10 2 1 2]));
        end

        function gathersRangesInOrder(testCase)
            bytes = uint8(1:10);

            gathered = protogen.runtime.gatherBytes(bytes, [2; 9; 6], [3; 8; 6]);

            testCase.verifyEqual(gathered, uint8([2 3 6]));
        end

        function textIsWrittenAsUtf8(testCase)
            bytes = protogen.runtime.writeScalar(uint8(10), "ß世", "string");

            testCase.verifyEqual(bytes, uint8([10 5 195 159 228 184 150]));
            testCase.verifyEqual(protogen.runtime.readScalar("", bytes, 3, 7, 2, "string"), "ß世");
        end

        function invalidUtf8IsRejectedOrReplaced(testCase)
            readScalar = @protogen.runtime.readScalar;
            readRepeated = @protogen.runtime.readRepeated;
            replacement = string(char(65533));
            % A lone byte 255, an overlong encoding and half a surrogate pair.
            for invalid = {uint8(255), uint8([192 128]), uint8([237 160 128])}
                bytes = invalid{1};
                nBytes = numel(bytes);
                testCase.verifyError(@() readScalar("", bytes, 1, nBytes, 2, "string"), "protobuf:wire:malformed");
                testCase.verifyError(@() readRepeated(bytes, 1, nBytes, 2, "string"), "protobuf:wire:malformed");
                testCase.verifyTrue(contains(readScalar("", bytes, 1, nBytes, 2, "string", false), replacement));
                testCase.verifyTrue(contains(readRepeated(bytes, 1, nBytes, 2, "string", false), replacement));
            end
            % The replacement character itself is valid text.
            testCase.verifyEqual(readScalar("", uint8([239 191 189]), 1, 3, 2, "string"), replacement);
        end
    end
end
