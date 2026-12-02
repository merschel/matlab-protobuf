function texts = jsonText(values, type, className, typeName)
    %JSONTEXT  JSON text of the values of a scalar field.
    %
    %   texts = jsonText(values, type, className, typeName) returns a string column with
    %   the JSON text of every element of VALUES for the field type TYPE of the
    %   proto language, following the JSON mapping of protocol buffers:
    %
    %     32-bit integers  numbers
    %     64-bit integers  strings, because JSON numbers lose digits elsewhere
    %     floats           numbers that read back unchanged; "NaN", "Infinity"
    %                      and "-Infinity" as strings
    %     bool             true or false
    %     string           string
    %     bytes            base64 string; VALUES is a uint8 array (one value)
    %                      or a cell array of them
    %     enum             name of the value, looked up in the enum class
    %                      CLASSNAME; a number without name stays a number.
    %                      TYPENAME is the full proto name of the enum; it
    %                      may be left out and only matters for
    %                      google.protobuf.NullValue, which is written as null
    %
    %   See also protogen.runtime.jsonScalar, protogen.runtime.jsonWrite.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        values
        type (1,1) string
        className (1,1) string
        typeName (1,1) string = ""
    end

    switch type
        case "string"
            % A char array is one text, not one text per character.
            values = reshape(string(values), [], 1);
            texts = strings(numel(values), 1);
            for idxValue = 1:numel(values)
                texts(idxValue) = jsonencode(values(idxValue));
            end
        case "bytes"
            if ~iscell(values)
                values = {values};
            end
            texts = strings(numel(values), 1);
            for idxValue = 1:numel(values)
                texts(idxValue) = """" + matlab.net.base64encode(reshape(uint8(values{idxValue}), 1, [])) + """";
            end
        case "bool"
            texts = string(logical(values(:)));
        case "enum"
            % The proto name, because the class has another name if
            % struct.proto was generated with the option Namespace.
            if typeName == "google.protobuf.NullValue"
                texts = repmat("null", numel(values), 1);
                return
            end
            names = feval(className + ".toName", int32(values(:)));
            % toName returns the number as text for values without name.
            isNamed = ~matches(names, regexpPattern("-?\d+"));
            texts = names;
            texts(isNamed) = """" + names(isNamed) + """";
        case {"int32", "sint32", "sfixed32"}
            % The class of the field rounds and saturates, as the binary encoding does.
            texts = compose("%d", int32(values(:)));
        case {"uint32", "fixed32"}
            texts = compose("%u", uint32(values(:)));
        case {"int64", "sint64", "sfixed64"}
            texts = """" + compose("%d", int64(values(:))) + """";
        case {"uint64", "fixed64"}
            texts = """" + compose("%u", uint64(values(:))) + """";
        case "double"
            values = double(values(:));
            texts = compose("%.15g", values);
            isInexact = double(texts) ~= values;
            texts(isInexact) = compose("%.17g", values(isInexact));
            texts = nonFinite(texts, values);
        case "float"
            values = single(values(:));
            texts = compose("%.7g", values);
            isInexact = single(double(texts)) ~= values;
            texts(isInexact) = compose("%.9g", values(isInexact));
            texts = nonFinite(texts, values);
        otherwise
            error("protobuf:runtime:unknownType", "Unknown scalar field type ""%s"".", type);
    end
end

function texts = nonFinite(texts, values)
    %NONFINITE  Replace the text of NaN and infinite values by their JSON strings.

    arguments
        texts (:,1) string
        values (:,1)
    end

    texts(isnan(values)) = """NaN""";
    texts(values == Inf) = """Infinity""";
    texts(values == -Inf) = """-Infinity""";
end
