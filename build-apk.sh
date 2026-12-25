#!/usr/bin/env bash
set -euo pipefail
APP_DIR="/home/can/yds-android-app"
SDK="/home/can/Android/Sdk"
BT="$SDK/build-tools/35.0.0"
PLATFORM="$SDK/platforms/android-35/android.jar"
BUILD="$APP_DIR/build"
SRC="$APP_DIR/android-src"
KEYSTORE="$APP_DIR/yds-debug.keystore"
OUT_APK="$APP_DIR/YDS-Master-987.apk"

rm -rf "$BUILD"
mkdir -p "$BUILD/gen" "$BUILD/obj" "$BUILD/dex" "$BUILD/res-flat" "$BUILD/assets"

# 1. Bundle words.js (so offline file:///android_asset works with zero CORS issues)
python3 -c "
import json
data = open('$APP_DIR/words.json', encoding='utf-8').read()
open('$BUILD/assets/words.js', 'w', encoding='utf-8').write('window.PRELOADED_WORDS = ' + data + ';\n')
"
cp "$APP_DIR/index.html" "$APP_DIR/words.json" "$APP_DIR/icon.svg" "$BUILD/assets/"

# 2. Compile resources
"$BT/aapt2" compile --dir "$SRC/res" -o "$BUILD/res-flat/res.zip"
"$BT/aapt2" link -I "$PLATFORM" \
    --manifest "$SRC/AndroidManifest.xml" \
    -A "$BUILD/assets" \
    -R "$BUILD/res-flat/res.zip" \
    --java "$BUILD/gen" \
    -o "$BUILD/unsigned.apk"

# 3. Compile Java (targeting JVM 11 bytecode — works on OpenJDK 25!)
javac --release 11 -classpath "$PLATFORM" -d "$BUILD/obj" \
    "$SRC/java/com/can/ydsmaster987/MainActivity.java" \
    "$BUILD/gen/com/can/ydsmaster987/R.java"

# 4. Dex
"$BT/d8" --lib "$PLATFORM" --min-api 24 --output "$BUILD/dex" \
    "$BUILD/obj/com/can/ydsmaster987/"*.class

# 5. Add classes.dex into APK
cd "$BUILD/dex"
zip -q -u "$BUILD/unsigned.apk" classes.dex
cd "$APP_DIR"

# 6. Zipalign
"$BT/zipalign" -f 4 "$BUILD/unsigned.apk" "$BUILD/aligned.apk"

# 7. Create keystore once & sign APK
if [ ! -f "$KEYSTORE" ]; then
    keytool -genkeypair -v -keystore "$KEYSTORE" -alias yds \
        -keyalg RSA -keysize 2048 -validity 10000 \
        -storepass android -keypass android \
        -dname "CN=YDS Master 987, OU=App, O=Can, L=TR, C=TR" >/dev/null 2>&1
fi

"$BT/apksigner" sign --ks "$KEYSTORE" --ks-key-alias yds \
    --ks-pass pass:android --key-pass pass:android \
    --out "$OUT_APK" "$BUILD/aligned.apk"

"$BT/apksigner" verify "$OUT_APK"
ls -lh "$OUT_APK"
echo "APK READY: $OUT_APK"
