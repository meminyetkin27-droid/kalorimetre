#!/usr/bin/env bash
# Kalorimetre APK'sını Gradle olmadan derler: aapt2 + javac + d8 + apksigner.
# Kullanım: bash build.sh   ->  dist/Kalorimetre.apk
set -euo pipefail
cd "$(dirname "$0")"

ROOT="$(pwd)"
TOOLS="$ROOT/.tools"
JAVA_HOME="$(ls -d "$TOOLS"/jdk-17* | head -1)"
SDK="$TOOLS/android-sdk"
BT="$SDK/build-tools/34.0.0"
ANDROID_JAR="$SDK/platforms/android-34/android.jar"
export JAVA_HOME PATH="$JAVA_HOME/bin:$PATH"

SRC="$ROOT/app/src/main"
OUT="$ROOT/build"
rm -rf "$OUT" && mkdir -p "$OUT/res" "$OUT/gen" "$OUT/classes" "$OUT/dex" "$ROOT/dist"

echo "> kaynaklar derleniyor"
"$BT/aapt2.exe" compile --dir "$SRC/res" -o "$OUT/res/res.zip"
"$BT/aapt2.exe" link -o "$OUT/base.apk" -I "$ANDROID_JAR" \
  --manifest "$SRC/AndroidManifest.xml" -A "$SRC/assets" \
  --java "$OUT/gen" --auto-add-overlay "$OUT/res/res.zip"

echo "> java derleniyor"
find "$SRC/java" "$OUT/gen" -name "*.java" | xargs -n1 cygpath -m > "$OUT/sources.txt"
javac -source 8 -target 8 -nowarn -encoding UTF-8 -classpath "$ANDROID_JAR" -d "$OUT/classes" @"$OUT/sources.txt" 2>&1 | grep -v "bootstrap classpath" || true

echo "> dex"
"$BT/d8.bat" --release --min-api 26 --lib "$ANDROID_JAR" --output "$OUT/dex" $(find "$OUT/classes" -name '*.class')

echo "> paketleniyor"
cp "$OUT/base.apk" "$OUT/unsigned.apk"
(cd "$OUT/dex" && jar uf "$OUT/unsigned.apk" classes.dex)
"$BT/zipalign.exe" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

KS="$ROOT/.tools/kalorimetre.keystore"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -storepass kalorimetre -keypass kalorimetre -alias kalorimetre \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Kalorimetre" >/dev/null 2>&1
fi
"$BT/apksigner.bat" sign --ks "$KS" --ks-pass pass:kalorimetre --key-pass pass:kalorimetre \
  --out "$ROOT/dist/Kalorimetre.apk" "$OUT/aligned.apk"
"$BT/apksigner.bat" verify "$ROOT/dist/Kalorimetre.apk"
echo "OK -> dist/Kalorimetre.apk"
