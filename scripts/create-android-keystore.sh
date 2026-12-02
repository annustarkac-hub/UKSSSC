#!/usr/bin/env bash
# Create the Android UPLOAD keystore and android/key.properties on YOUR machine.
# Run once. Back up the .jks file and passwords offline (losing them means you
# cannot publish updates under the same app identity). Never commit either file.
#   scripts/create-android-keystore.sh [/path/to/upload-keystore.jks]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KS="${1:-$HOME/uksssc-upload-keystore.jks}"
PROPS="$ROOT/apps/student_flutter/android/key.properties"
command -v keytool >/dev/null || { echo "keytool not found (install a JDK 17+)"; exit 1; }
[ -e "$KS" ] && { echo "$KS already exists; refusing to overwrite"; exit 1; }
read -rsp "Choose a keystore password (min 6 chars): " PW; echo
[ ${#PW} -ge 6 ] || { echo "too short"; exit 1; }
read -rp "Your name or organisation for the certificate: " CN
keytool -genkeypair -v -keystore "$KS" -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload -storepass "$PW" -keypass "$PW" -dname "CN=${CN}, C=IN"
umask 077
cat > "$PROPS" <<PROPS
storePassword=$PW
keyPassword=$PW
keyAlias=upload
storeFile=$KS
PROPS
echo "Created $KS and $PROPS (gitignored). Back up the keystore and password now."
echo "SHA-256 of the signing certificate:"
keytool -list -v -keystore "$KS" -alias upload -storepass "$PW" | grep -E "SHA256:"
