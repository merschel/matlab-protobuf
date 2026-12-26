function isInRange = isInJsonRange(seconds, kind)
    %ISINJSONRANGE  True for seconds of a Timestamp or Duration that have a JSON form.
    %
    %   isInRange = isInJsonRange(seconds, kind) checks the whole seconds of a
    %   message of the type google.protobuf.KIND, "Timestamp" or "Duration":
    %
    %     Timestamp  seconds since 1970-01-01T00:00:00Z, from
    %                0001-01-01T00:00:00Z to 9999-12-31T23:59:59Z
    %     Duration   up to 315576000000 seconds in both directions, about
    %                10000 years
    %
    %   The limits are those of timestamp.proto and duration.proto. toJson and
    %   fromJson both ask this function, so that what is read can be written.
    %
    %   See also protogen.runtime.jsonWellKnownText, protogen.runtime.jsonWellKnownValue.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        seconds (1,1) {mustBeNumeric}
        kind (1,1) string {mustBeMember(kind, ["Timestamp", "Duration"])}
    end

    if kind == "Timestamp"
        isInRange = seconds >= -62135596800 && seconds <= 253402300799;
    else
        isInRange = abs(seconds) <= 315576000000;
    end
end
