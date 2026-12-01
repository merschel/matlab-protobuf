function bytes = writeDelimited(tag, payload)
    %WRITEDELIMITED  Encode a length-delimited field.
    %
    %   bytes = writeDelimited(tag, payload) returns the encoded TAG followed
    %   by the length of PAYLOAD as varint and PAYLOAD itself, as uint8 row.
    %   Embedded messages, strings, bytes and packed repeated fields are
    %   written this way.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        tag (1,:) uint8
        payload (1,:) uint8
    end

    import protogen.runtime.encodeVarints

    bytes = [tag, encodeVarints(uint64(numel(payload))), payload];
end
