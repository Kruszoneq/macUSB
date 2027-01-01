#!/bin/sh
#
# Xcode build phase of the macUSB app target: copies the prebuilt wimlib-imagex
# into Contents/Library/Helpers and signs it with the app's signing identity,
# Hardened Runtime, and the code identifier the privileged helper requires.

set -eu

CODE_IDENTIFIER="com.kruszoneq.macusb.thirdparty.wimlib-imagex"

source_binary="${SRCROOT}/ThirdParty/wimlib/bin/wimlib-imagex"
destination="${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Library/Helpers/wimlib-imagex"

# With user script sandboxing, the phase may write only its declared output.
# codesign creates a temporary file next to the file it signs, so the program
# is signed in a temporary folder and then copied to the declared output.
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/macusb-wimlib.XXXXXX")
trap 'rm -rf "$work_dir"' EXIT
signed_binary="$work_dir/wimlib-imagex"
ditto "$source_binary" "$signed_binary"
chmod 0755 "$signed_binary"

identity="${EXPANDED_CODE_SIGN_IDENTITY:-}"
if [ "${CODE_SIGNING_ALLOWED:-YES}" != "YES" ] || [ -z "$identity" ]; then
    # Unsigned local builds still need a valid ad hoc signature to run on Apple
    # silicon. The helper refuses this copy because it lacks the team signature.
    identity="-"
fi

timestamp_option="--timestamp=none"
if [ "${CONFIGURATION:-}" = "Release" ] && [ "$identity" != "-" ]; then
    timestamp_option="--timestamp"
fi

codesign --force \
    --sign "$identity" \
    --options runtime \
    "$timestamp_option" \
    --identifier "$CODE_IDENTIFIER" \
    "$signed_binary"

mkdir -p "$(dirname "$destination")"
rm -f "$destination"
ditto "$signed_binary" "$destination"
