function names = jsonWellKnownNames()
    %JSONWELLKNOWNNAMES  Types of google.protobuf with a JSON form of their own.
    %
    %   names = jsonWellKnownNames() returns the full proto names of the types
    %   that are not written as JSON object with one member per field. Packed
    %   into an Any, such a message appears as member "value".
    %
    %   See also protogen.runtime.jsonWellKnownText.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    names = "google.protobuf." + ["Timestamp", "Duration", "DoubleValue", "FloatValue", "Int64Value", ...
        "UInt64Value", "Int32Value", "UInt32Value", "BoolValue", "StringValue", "BytesValue", "Struct", ...
        "Value", "ListValue", "FieldMask", "Any"];
end
