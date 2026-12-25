#!/usr/bin/env bash
# use-license-token.sh  Pass a MATLAB batch licensing token on to the later steps of a job.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#
# TOKEN holds the secret MLM_LICENSE_TOKEN, or nothing if the repository has no
# such secret or the run comes from a fork. The variable MLM_LICENSE_TOKEN is
# only set if there is a token, because the MATLAB actions license MATLAB
# themselves in a public repository as long as it is not set.
#
# All later steps of the job see the variable. The step after the last one that
# runs MATLAB must therefore empty it, see .github/workflows/ci.yml.
set -euo pipefail

if [ -n "${TOKEN:-}" ]; then
    echo "MLM_LICENSE_TOKEN=$TOKEN" >> "$GITHUB_ENV"
    echo "Using the batch licensing token."
else
    echo "There is no batch licensing token; the plugin test will be skipped."
fi
