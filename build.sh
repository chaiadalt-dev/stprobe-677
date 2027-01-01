#!/data/data/com.termux/files/usr/bin/bash
# Build STProbe on-device with Termux (aapt2 + d8 + apksigner).
# Run from the repo root: bash build.sh
set -u

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/app"
OUT="$ROOT/out"
BUILD="$ROOT/build"

# android.jar: try the usual on-device locations, then honour an override.
if [ -z "${ANDROID_JAR:-}" ]; then
  for c in /system/framework/android.jar \
           /system/framework/framework.jar \
           /apex/com.android.art/javalib/core-oj.jar; do
    [ -f "$c" ] && ANDROID_JAR="$c" && break
  done
fi
if [ -z "${ANDROID_JAR:-}" ] || [ ! -f "$ANDROID_JAR" ]; then
  echo "ERROR: android.jar not found."
  echo "Set it explicitly, e.g. ANDROID_JAR=/path/to/android.jar bash build.sh"
  exit 1
fi
echo "Using android.jar: $ANDROID_JAR"

for t in javac d8 aapt2 apksigner keytool; do
  command -v "$t" >/dev/null 2>&1 || { echo "ERROR: missing tool: $t"; exit 1; }
done

rm -rf "$BUILD" "$OUT"
mkdir -p "$BUILD/classes" "$BUILD/dex" "$OUT"

# 1. Compile Java
find "$APP/src" -name '*.java' > "$BUILD/sources.txt"
javac --release 8 -bootclasspath "$ANDROID_JAR" -d "$BUILD/classes" @"$BUILD/sources.txt" \
  || { echo "ERROR: javac failed"; exit 1; }

# 2. Dex
find "$BUILD/classes" -name '*.class' > "$BUILD/classes.txt"
d8 --min-api 21 --output "$BUILD/dex" @"$BUILD/classes.txt" \
  || { echo "ERROR: d8 failed"; exit 1; }

# 3. Link resources + manifest into an unsigned APK base
aapt2 link -o "$BUILD/base.apk" \
  --manifest "$APP/AndroidManifest.xml" \
  -I "$ANDROID_JAR" \
  --min-sdk-version 21 --target-sdk-version 29 \
  || { echo "ERROR: aapt2 link failed"; exit 1; }

# 4. Drop the dex in and zip it up
cd "$BUILD" && cp dex/classes.dex . && zip -q base.apk classes.dex && cd "$ROOT"

# 5. Keystore (created once, reused)
KS="$ROOT/debug.keystore"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -alias stprobe \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass android -keypass android \
    -dname "CN=STProbe,O=Local,C=IL" \
    || { echo "ERROR: keytool failed"; exit 1; }
fi

# 6. Align and sign
zipalign -f 4 "$BUILD/base.apk" "$BUILD/aligned.apk" 2>/dev/null || cp "$BUILD/base.apk" "$BUILD/aligned.apk"
apksigner sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
  --out "$OUT/stprobe.apk" "$BUILD/aligned.apk" \
  || { echo "ERROR: apksigner failed"; exit 1; }

echo "OK: $OUT/stprobe.apk"
ls -l "$OUT/stprobe.apk"
