classdef PerformanceTest < matlab.perftest.TestCase
    %PERFORMANCETEST  Running times of the code that handles many values at once.
    %
    %   Repeated fields are decoded and encoded without a loop over their
    %   values, and JSON reads lists of numbers in one call. A change that
    %   brings such a loop back, or that searches a list per element, is
    %   still correct, so no other test notices it. Times that depend on the
    %   machine are not compared; every test compares two times of one run:
    %
    %   - The operation runs on an input and on one that is eight times as
    %     large. The time must grow about as the input does; with a search
    %     per element it would grow 64 times, far beyond the limit of 24.
    %   - Where many values are handled in one call, the time per value must
    %     be at most a quarter of the time that the runtime needs for a
    %     single value. A loop over the values would take about that time.
    %
    %   The comparisons do not hold while the profiler runs, so the task
    %   coverage of the build leaves this class out.
    %
    %   The class is a performance test as well: "buildtool benchmark" (or
    %   runperf) measures the operation on the larger input and reports the
    %   times, see buildfile.m.
    %
    %   The messages are those of the descriptor classes of the generator,
    %   which are generated code, so the tests need no protoc.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    properties (Constant)
        % How much larger the second input of every test is.
        Factor = 8
        % Largest ratio of the two times that still counts as linear growth.
        MaxRatio = 24
        % How many times faster a value among many must be handled than one
        % alone. Measured were 11 (writing JSON numbers) to 100 (varints).
        MinSpeedup = 4
    end

    methods (TestClassSetup)
        function addToolboxToPath(testCase)
            import matlab.unittest.fixtures.PathFixture
            projectFolder = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(PathFixture(fullfile(projectFolder, "toolbox")));
        end
    end

    methods (Test)
        function encodesPackedIntegers(testCase)
            encode = @protogen.descriptor.SourceCodeInfo.Location.encode;

            secondsPerValue = testCase.verifyLinearTime(@PerformanceTest.locationWithNumbers, encode, 100000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, ...
                @() protogen.runtime.writeScalar(uint8(8), int32(123456), "int32"));
        end

        function decodesPackedIntegers(testCase)
            prepare = @(nValues) protogen.descriptor.SourceCodeInfo.Location.encode( ...
                PerformanceTest.locationWithNumbers(nValues));

            secondsPerValue = testCase.verifyLinearTime(prepare, @protogen.descriptor.SourceCodeInfo.Location.decode, 100000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, PerformanceTest.readOneValue(int32(123456), "int32"));
        end

        function encodesPackedSint64(testCase)
            % The type of the example in the README: zigzag and varints of up to five bytes.
            encode = @(numbers) protogen.runtime.writePacked(uint8(10), numbers, "sint64");

            secondsPerValue = testCase.verifyLinearTime(@PerformanceTest.signedNumbers, encode, 250000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, ...
                @() protogen.runtime.writeScalar(uint8(8), int64(-123456), "sint64"));
        end

        function decodesPackedSint64(testCase)
            prepare = @(nValues) protogen.runtime.writePacked(uint8(10), PerformanceTest.signedNumbers(nValues), "sint64");

            secondsPerValue = testCase.verifyLinearTime(prepare, @(bytes) PerformanceTest.readField(bytes, "sint64"), 250000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, PerformanceTest.readOneValue(int64(-123456), "sint64"));
        end

        function decodesUnpackedIntegers(testCase)
            % One tag per value: splitFields walks the fields, readRepeated
            % must still decode them in one call.
            prepare = @(nValues) protogen.runtime.writeUnpacked(uint8(8), uint32(mod((1:nValues)' * 7919, 1000000)), "uint32");

            secondsPerValue = testCase.verifyLinearTime(prepare, @(bytes) PerformanceTest.readField(bytes, "uint32"), 30000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, PerformanceTest.readOneValue(uint32(123456), "uint32"));
        end

        function encodesManyMessages(testCase)
            encode = @protogen.descriptor.DescriptorProto.encode;

            testCase.verifyLinearTime(@PerformanceTest.messageWithFields, encode, 250);
        end

        function decodesManyMessages(testCase)
            prepare = @(nFields) protogen.descriptor.DescriptorProto.encode(PerformanceTest.messageWithFields(nFields));

            testCase.verifyLinearTime(prepare, @protogen.descriptor.DescriptorProto.decode, 250);
        end

        function encodesManyStrings(testCase)
            encode = @protogen.descriptor.SourceCodeInfo.Location.encode;

            testCase.verifyLinearTime(@PerformanceTest.locationWithComments, encode, 15000);
        end

        function decodesManyStrings(testCase)
            prepare = @(nTexts) protogen.descriptor.SourceCodeInfo.Location.encode( ...
                PerformanceTest.locationWithComments(nTexts));

            testCase.verifyLinearTime(prepare, @protogen.descriptor.SourceCodeInfo.Location.decode, 15000);
        end

        function writesJsonNumberList(testCase)
            toJson = @protogen.descriptor.SourceCodeInfo.Location.toJson;

            secondsPerValue = testCase.verifyLinearTime(@PerformanceTest.locationWithNumbers, toJson, 50000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, ...
                @() protogen.runtime.jsonScalarText(int32(123456), "int32", ""));
        end

        function readsJsonNumberList(testCase)
            prepare = @(nValues) protogen.descriptor.SourceCodeInfo.Location.toJson( ...
                PerformanceTest.locationWithNumbers(nValues));

            secondsPerValue = testCase.verifyLinearTime(prepare, @protogen.descriptor.SourceCodeInfo.Location.fromJson, 50000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, ...
                @() protogen.runtime.jsonScalarValue('123456', "int32", ""));
        end

        function readsJsonListOfUint64(testCase)
            % A zero among the numbers once sent the whole list the slow way.
            readNumbers = @(text) protogen.runtime.jsonNumbers(text, "uint64");

            secondsPerValue = testCase.verifyLinearTime(@PerformanceTest.unsignedNumberText, readNumbers, 100000);
            testCase.verifyFasterThanOneByOne(secondsPerValue, ...
                @() protogen.runtime.jsonScalarValue('123456', "uint64", ""));
        end

        function writesJsonOfManyMessages(testCase)
            toJson = @protogen.descriptor.DescriptorProto.toJson;

            testCase.verifyLinearTime(@PerformanceTest.messageWithFields, toJson, 250);
        end

        function readsJsonOfManyMessages(testCase)
            % The JSON mapping looks up the schema for every message that it reads.
            prepare = @(nFields) protogen.descriptor.DescriptorProto.toJson(PerformanceTest.messageWithFields(nFields));

            testCase.verifyLinearTime(prepare, @protogen.descriptor.DescriptorProto.fromJson, 250);
        end
    end

    methods (Access = private)
        function secondsPerValue = verifyLinearTime(testCase, prepare, operation, nSmall)
            %VERIFYLINEARTIME  Verify that the time of an operation grows as its input does.
            %   PREPARE(n) returns the input of size n, OPERATION takes it.
            %   The operation runs on the inputs of the sizes NSMALL and
            %   NSMALL * Factor; the shortest of three times counts for each.
            %   A performance test measures one run on the larger input.
            %   Returns the time of the larger input per unit of its size.
            small = prepare(nSmall);
            large = prepare(nSmall * testCase.Factor);
            % The first call also loads the functions.
            operation(small);
            secondsSmall = PerformanceTest.shortestTime(operation, small);

            testCase.startMeasuring();
            operation(large);
            testCase.stopMeasuring();

            secondsLarge = PerformanceTest.shortestTime(operation, large);
            testCase.verifyLessThan(secondsLarge / secondsSmall, testCase.MaxRatio, ...
                sprintf("The input grew %d times, but the time from %.1f ms to %.1f ms.", ...
                testCase.Factor, 1000 * secondsSmall, 1000 * secondsLarge));
            secondsPerValue = secondsLarge / (nSmall * testCase.Factor);
        end

        function verifyFasterThanOneByOne(testCase, secondsPerValue, handleOne)
            %VERIFYFASTERTHANONEBYONE  Verify that a value among many is handled far faster than one alone.
            %   HANDLEONE is a function without input that does for one value
            %   what the measured operation did for many. It runs 2000 times;
            %   the shortest of three such runs gives the time of one value.
            nCalls = 2000;
            handleOne();
            secondsAlone = Inf;
            for idxRun = 1:3
                started = tic;
                for idxCall = 1:nCalls
                    handleOne();
                end
                secondsAlone = min(secondsAlone, toc(started) / nCalls);
            end
            testCase.verifyLessThan(secondsPerValue * testCase.MinSpeedup, secondsAlone, ...
                sprintf("A value among many takes %.3f us, one alone %.3f us.", ...
                1e6 * secondsPerValue, 1e6 * secondsAlone));
        end
    end

    methods (Static, Access = private)
        function seconds = shortestTime(operation, argument)
            %SHORTESTTIME  Shortest of three running times of an operation in seconds.
            %   The shortest time is the one that other processes disturbed least.
            arguments
                operation (1,1) function_handle
                argument
            end

            seconds = Inf;
            for idxRun = 1:3
                started = tic;
                operation(argument);
                seconds = min(seconds, toc(started));
            end
        end

        function numbers = signedNumbers(nValues)
            %SIGNEDNUMBERS  Column of int64 between -5e8 and 5e8 without a pattern.
            arguments
                nValues (1,1) double {mustBeInteger, mustBePositive}
            end

            numbers = int64(mod((1:nValues)' * 7919, 1000000000)) - 500000000;
        end

        function text = unsignedNumberText(nValues)
            %UNSIGNEDNUMBERTEXT  Numbers as a JSON array holds them, with a zero among them.
            %   char, as jsonParse passes the text of a number array on.
            arguments
                nValues (1,1) double {mustBeInteger, mustBePositive}
            end

            numbers = mod((1:nValues)' * 7919, 1000000);
            numbers(5) = 0;
            text = char(join(string(numbers), ","));
        end

        function message = locationWithNumbers(nValues)
            %LOCATIONWITHNUMBERS  SourceCodeInfo.Location with NVALUES numbers in its packed field path.
            arguments
                nValues (1,1) double {mustBeInteger, mustBePositive}
            end

            message = protogen.descriptor.SourceCodeInfo.Location.new();
            message.path = int32(mod((1:nValues)' * 7919, 1000000) - 500000);
        end

        function message = locationWithComments(nTexts)
            %LOCATIONWITHCOMMENTS  SourceCodeInfo.Location with NTEXTS texts in its repeated string field.
            arguments
                nTexts (1,1) double {mustBeInteger, mustBePositive}
            end

            message = protogen.descriptor.SourceCodeInfo.Location.new();
            message.leading_detached_comments = "comment " + (1:nTexts)';
        end

        function message = messageWithFields(nFields)
            %MESSAGEWITHFIELDS  DescriptorProto with NFIELDS embedded field descriptors.
            arguments
                nFields (1,1) double {mustBeInteger, mustBePositive}
            end

            field = protogen.descriptor.FieldDescriptorProto.new();
            field.name = "field";
            field.number = int32(1);
            field.type = int32(5);
            field.json_name = "field";
            message = protogen.descriptor.DescriptorProto.new();
            message.name = "Message";
            message.field = repmat(field, nFields, 1);
        end

        function handleOne = readOneValue(number, type)
            %READONEVALUE  Function that decodes one field with the value NUMBER of the type TYPE.
            arguments
                number (1,1)
                type (1,1) string
            end

            % Field 1 as varint: one byte for the tag, then the value.
            bytes = protogen.runtime.writeScalar(uint8(8), number, type);
            current = zeros(1, 1, class(number));
            handleOne = @() protogen.runtime.readScalar(current, bytes, 2, numel(bytes), 0, type);
        end

        function numbers = readField(bytes, type)
            %READFIELD  Split an encoding and decode the occurrences of its one repeated field.
            arguments
                bytes (1,:) uint8
                type (1,1) string
            end

            [~, wireTypes, idxStarts, idxEnds] = protogen.runtime.splitFields(bytes);
            numbers = protogen.runtime.readRepeated(bytes, idxStarts, idxEnds, wireTypes, type);
        end
    end
end
