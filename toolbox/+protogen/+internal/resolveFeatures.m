function features = resolveFeatures(parent, options)
    %RESOLVEFEATURES  Apply the feature overrides of an element to inherited features.
    %
    %   features = resolveFeatures(parent, options) returns the features of a
    %   file, message, oneof, field or enum. PARENT holds the features of the
    %   enclosing element, see fileFeatures. OPTIONS is the options message of
    %   the element or []; its field features (a FeatureSet) overrides the
    %   inherited values that it sets.
    %
    %   See also protogen.internal.fileFeatures.

    % Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

    arguments
        parent (1,1) struct
        options
    end

    import protogen.internal.valueOr

    features = parent;
    overrides = valueOr(options, "features", []);
    if isempty(overrides)
        return
    end
    for name = string(fieldnames(parent))'
        % 0 is the UNKNOWN value of every feature enum.
        override = valueOr(overrides, name, int32(0));
        if override ~= 0
            features.(name) = override;
        end
    end
end
