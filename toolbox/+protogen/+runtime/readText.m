function text = readText(bytes, isUtf8Checked)
    %READTEXT  Text of a string field from its UTF-8 encoding.
    %
    %   text = readText(bytes, isUtf8Checked) returns the string scalar that
    %   the uint8 row BYTES encodes.
    %
    %   If ISUTF8CHECKED is true, bytes that are no valid UTF-8 throw
    %   protobuf:wire:malformed. That is what the feature utf8_validation =
    %   VERIFY demands, the default of proto3 and of the editions. If it is
    %   false, as for proto2 files, invalid bytes become the replacement
    %   character U+FFFD; the original bytes cannot be kept in a string.
    %
    %   See also protogen.runtime.readScalar, protogen.runtime.readRepeated.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        bytes (1,:) uint8
        isUtf8Checked (1,1) logical
    end

    % char, because native2unicode returns it and the text is compared with it.
    chars = native2unicode(bytes, "UTF-8");
    % native2unicode replaces invalid bytes by U+FFFD. A text with this
    % character is only valid if it also encodes to the bytes it came from.
    if isUtf8Checked && any(chars == char(65533)) && ~isequal(unicode2native(chars, "UTF-8"), bytes)
        error("protobuf:wire:malformed", "A string field holds bytes that are no valid UTF-8.");
    end
    text = string(chars);
end
