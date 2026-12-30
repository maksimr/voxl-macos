#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

identity=$(git config --local --get voxl.signingIdentity || test "$?" -eq 1)
if [[ -z $identity ]]; then
    echo "Ad hoc signing: macOS may require new permissions after a rebuild. See docs/development.md." >&2
    identity=-
fi
codesign --force --sign "$identity" --identifier local.voxl.desktop.host Voxl.app/Contents/Helpers/voxl-host
codesign --force --sign "$identity" Voxl.app
codesign --verify --deep --strict Voxl.app
