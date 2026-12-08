#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Fetches what the build needs and the repository doesn't hold: the frameworks
# the app links (crate, libslirp and GLib, idevice) and StikJIT, each from a
# release pinned in its script and checked against a SHA-256. On a Mac these
# are run by hand before XcodeGen; in CI, `.ios-ci.yml`'s generate_command runs
# this first, because project.yml's framework dependencies must exist by the
# time the project is generated.
#
#     ./Scripts/ci-prepare.sh
set -euo pipefail

cd "$(dirname "$0")/.."
./Scripts/fetch-frameworks.sh
./Scripts/fetch-stikjit.sh
./Scripts/fetch-crate.sh
