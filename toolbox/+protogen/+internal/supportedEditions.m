function editions = supportedEditions()
    %SUPPORTEDEDITIONS  Numbers of the editions that the generator knows.
    %
    %   editions = supportedEditions() returns the numbers of
    %   google.protobuf.Edition in ascending order: 1000 is edition 2023, 1001
    %   is 2024 and 1002 is 2026. They share their feature defaults, see
    %   fileFeatures. A new edition is added here after checking its
    %   edition_defaults in descriptor.proto; the plugin reports the last one
    %   to protoc as maximum_edition.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    editions = [1000 1001 1002];
end
