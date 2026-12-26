function texts = jsonScalarText(elements, type, className, typeName)
    %JSONSCALARTEXT  JSON text of the values of a scalar field.
    %
    %   texts = jsonScalarText(elements, type, className, typeName) returns a string column with
    %   the JSON text of every element of ELEMENTS for the field type TYPE of the
    %   proto language, following the JSON mapping of protocol buffers:
    %
    %     32-bit integers  numbers
    %     64-bit integers  strings, because JSON numbers lose digits elsewhere
    %     floats           numbers that read back unchanged, -0 as -0.0;
    %                      "NaN", "Infinity" and "-Infinity" as strings
    %     bool             true or false
    %     string           string; a missing one throws
    %                      protobuf:message:invalidValue
    %     bytes            base64 string; ELEMENTS is a uint8 array (one value)
    %                      or a cell array of them
    %     enum             name of the value, looked up in the enum class
    %                      CLASSNAME, or the name that the schema sets for
    %                      JSON; a number without name stays a number.
    %                      TYPENAME is the full proto name of the enum; it
    %                      may be left out and only matters for
    %                      google.protobuf.NullValue, which is written as null
    %
    %   NaN in an integer, bool, enum or bytes field throws
    %   protobuf:message:invalidValue.
    %
    %   See also protogen.runtime.jsonScalarValue, protogen.runtime.jsonWrite.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        elements
        type (1,1) string
        className (1,1) string
        typeName (1,1) string = ""
    end

    import protogen.runtime.enumJsonNames
    import protogen.runtime.rejectMissing
    import protogen.runtime.rejectNaN

    rejectNaN(elements, type);
    switch type
        case "string"
            % A char array is one text, not one text per character.
            elements = reshape(string(elements), [], 1);
            rejectMissing(elements);
            texts = strings(numel(elements), 1);
            for idxValue = 1:numel(elements)
                texts(idxValue) = jsonencode(elements(idxValue));
            end
        case "bytes"
            if ~iscell(elements)
                elements = {elements};
            end
            texts = strings(numel(elements), 1);
            for idxValue = 1:numel(elements)
                rejectNaN(elements{idxValue}, type);
                texts(idxValue) = """" + matlab.net.base64encode(reshape(uint8(elements{idxValue}), 1, [])) + """";
            end
        case "bool"
            texts = string(logical(elements(:)));
        case "enum"
            % The proto name, because the class has another name if
            % struct.proto was generated with the option Namespace.
            if typeName == "google.protobuf.NullValue"
                texts = repmat("null", numel(elements), 1);
                return
            end
            names = feval(className + ".toName", int32(elements(:)));
            % toName returns the number as text for values without name.
            isNamed = ~matches(names, regexpPattern("-?[0-9]+"));
            texts = names;
            texts(isNamed) = """" + names(isNamed) + """";
            % A name for JSON can be any text, also one that looks like a number.
            jsonNames = enumJsonNames(className);
            for name = reshape(keys(jsonNames), 1, [])
                texts(names == name) = jsonencode(jsonNames(name));
            end
        case {"int32", "sint32", "sfixed32"}
            % The class of the field rounds and saturates, as the binary encoding does.
            texts = compose("%d", int32(elements(:)));
        case {"uint32", "fixed32"}
            texts = compose("%u", uint32(elements(:)));
        case {"int64", "sint64", "sfixed64"}
            texts = """" + compose("%d", int64(elements(:))) + """";
        case {"uint64", "fixed64"}
            texts = """" + compose("%u", uint64(elements(:))) + """";
        case "double"
            elements = double(elements(:));
            texts = compose("%.15g", elements);
            isInexact = double(texts) ~= elements;
            texts(isInexact) = compose("%.17g", elements(isInexact));
            texts = specialValues(texts, elements);
        case "float"
            elements = single(elements(:));
            texts = compose("%.7g", elements);
            isInexact = single(double(texts)) ~= elements;
            texts(isInexact) = compose("%.9g", elements(isInexact));
            texts = specialValues(texts, elements);
        otherwise
            error("protobuf:runtime:unknownType", "Unknown scalar field type ""%s"".", type);
    end
end

function texts = specialValues(texts, elements)
    %SPECIALVALUES  Replace the text of -0, NaN and infinite values by their JSON form.

    arguments
        texts (:,1) string
        elements (:,1)
    end

    % -0 looks like an integer, and several libraries read the integer -0 as 0.
    texts(texts == "-0") = "-0.0";
    texts(isnan(elements)) = """NaN""";
    texts(elements == Inf) = """Infinity""";
    texts(elements == -Inf) = """-Infinity""";
end
