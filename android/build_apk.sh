#!/usr/bin/env bash
# Tathagata PSC Academy Manage — APK build (bina Gradle ke).
# Pehli baar JDK + Android build-tools + platform download hoga
# (~/workspace/android-sdk-cache me), phir wahi use hoga.
# Output: ~/workspace/your_files/Tathagata-PSC-Academy-Manage.apk
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
CACHE="$HOME/workspace/android-sdk-cache"
OUT="$HOME/workspace/your_files/Tathagata-PSC-Academy-Manage.apk"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$CACHE" "$(dirname "$OUT")"

if [ ! -d "$CACHE/jdk" ]; then
  [ -f "$CACHE/jdk.tar.gz" ] || curl -sL -o "$CACHE/jdk.tar.gz" \
    "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse"
  mkdir -p "$CACHE/jdk" && tar xzf "$CACHE/jdk.tar.gz" -C "$CACHE/jdk" --strip-components=1
fi
if [ ! -d "$CACHE/build-tools" ]; then
  [ -f "$CACHE/build-tools.zip" ] || curl -sL -o "$CACHE/build-tools.zip" \
    "https://dl.google.com/android/repository/build-tools_r34-linux.zip"
  (cd "$CACHE" && unzip -q -o build-tools.zip && mv android-14 build-tools)
fi
if [ ! -f "$CACHE/android.jar" ]; then
  [ -f "$CACHE/platform.zip" ] || curl -sL -o "$CACHE/platform.zip" \
    "https://dl.google.com/android/repository/platform-34-ext7_r03.zip"
  (cd "$CACHE" && unzip -q -o platform.zip && cp android-34/android.jar .)
fi
export JAVA_HOME="$CACHE/jdk"
export PATH="$JAVA_HOME/bin:$PATH"
BT="$CACHE/build-tools"
JAR="$CACHE/android.jar"
SRC="$HERE/app/src/main"

# Resources compile + link (manifest me version yahi se)
"$BT/aapt2" compile --dir "$SRC/res" -o "$WORK/res.zip"
"$BT/aapt2" link -o "$WORK/app-unsigned.apk" -I "$JAR" \
  --manifest "$SRC/AndroidManifest.xml" \
  --java "$WORK/gen" \
  --min-sdk-version 24 --target-sdk-version 34 \
  --version-code 2 --version-name 1.1 \
  "$WORK/res.zip"

# Java compile -> dex
mkdir -p "$WORK/classes"
find "$SRC/java" "$WORK/gen" -name '*.java' > "$WORK/sources.txt"
"$JAVA_HOME/bin/javac" -encoding UTF-8 -source 8 -target 8 -bootclasspath "$JAR" \
  -d "$WORK/classes" @"$WORK/sources.txt" 2>/dev/null || \
"$JAVA_HOME/bin/javac" -encoding UTF-8 --release 8 -cp "$JAR" \
  -d "$WORK/classes" @"$WORK/sources.txt"
"$BT/d8" --lib "$JAR" --min-api 24 --output "$WORK" \
  $(find "$WORK/classes" -name '*.class')

# Dex APK me dalo, align karo, sign karo (debug key — seedha install ke liye)
(cd "$WORK" && zip -q app-unsigned.apk classes.dex)
"$BT/zipalign" -f 4 "$WORK/app-unsigned.apk" "$WORK/app-aligned.apk"
if [ ! -f "$HOME/workspace/academy-manage-keys/manage.keystore" ]; then
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$HOME/workspace/academy-manage-keys/manage.keystore" \
    -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Tathagata PSC Academy, O=Tathagata PSC Academy, C=IN" >/dev/null 2>&1
fi
"$BT/apksigner" sign --ks "$HOME/workspace/academy-manage-keys/manage.keystore" \
  --ks-pass pass:android --key-pass pass:android \
  --out "$OUT" "$WORK/app-aligned.apk"
"$BT/apksigner" verify "$OUT"
echo "APK ban gaya: $OUT ($(du -h "$OUT" | cut -f1))"
