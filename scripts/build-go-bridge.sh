#!/bin/sh
# SPDX-License-Identifier: MIT
#
# Builds libwg-go.a from the WireGuardKit checkout. Xcode runs this with its build settings
# in the environment. Archives use a deeper build folder than normal builds, so the checkout
# is found from the part of the path before "/Build/".
set -e
cd "${BUILD_DIR%%/Build/*}/SourcePackages/checkouts/wireguard-apple/Sources/WireGuardKitGo"
exec /usr/bin/make "$@"
