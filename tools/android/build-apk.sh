#!/usr/bin/env bash
# Compila el APK DENTRO del contenedor usagi-android-build (lo lanza
# tools/export.py: destino "android"). Sin Gradle: las herramientas del SDK
# a mano, que para una app de un archivo es más simple y rápido.
#
#   aapt2 compile/link  recursos + AndroidManifest.xml -> apk sin código
#   javac + d8          MainActivity.java -> classes.dex
#   zip, zipalign       el código y la web del juego (assets/web/) en el apk
#   apksigner           firma con la clave de /keys (la crea la primera vez)
#
# Entradas: /src (tools/android/ del repo), /web (la exportación web descomprimida),
# /icon.png; variables APP_ID, APP_NAME, VERSION_CODE, VERSION_NAME.
# Salida: /out/app.apk
set -euo pipefail

BT="$ANDROID_HOME/build-tools/$BUILD_TOOLS"
JAR="$ANDROID_HOME/platforms/android-$PLATFORM/android.jar"
W=/tmp/build
rm -rf "$W" && mkdir -p "$W/res/values" "$W/res/mipmap" "$W/compiled" "$W/classes" "$W/dex" "$W/apk/assets"

# Recursos: el nombre y el icono.
name_xml=$(printf '%s' "$APP_NAME" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/"/\\"/g; s/'"'"'/\\'"'"'/g')
printf '<resources><string name="app_name">%s</string></resources>\n' "$name_xml" > "$W/res/values/strings.xml"
cp /icon.png "$W/res/mipmap/ic_launcher.png"
"$BT/aapt2" compile --dir "$W/res" -o "$W/compiled/res.zip"

"$BT/aapt2" link -o "$W/base.apk" -I "$JAR" --manifest /src/AndroidManifest.xml \
  --rename-manifest-package "$APP_ID" --version-code "$VERSION_CODE" --version-name "$VERSION_NAME" \
  --min-sdk-version 24 --target-sdk-version 34 --java "$W/gen" "$W/compiled/res.zip"

javac -nowarn --release 11 -classpath "$JAR" -d "$W/classes" \
  $(find /src/src "$W/gen" -name '*.java') 2>&1 | grep -v "^Note:" || true
"$BT/d8" --release --min-api 24 --lib "$JAR" --output "$W/dex" $(find "$W/classes" -name '*.class')

cp -r /web "$W/apk/assets/web"
cp "$W/base.apk" "$W/unsigned.apk"
(cd "$W/dex" && zip -q -j "$W/unsigned.apk" classes.dex)
# Los .wasm y .usagi sin comprimir: se leen más rápido.
(cd "$W/apk" && zip -q -r -0 "$W/unsigned.apk" assets)
"$BT/zipalign" -f -p 4 "$W/unsigned.apk" "$W/aligned.apk"

# La clave de firma: siempre la misma (si cambia, Android no deja
# actualizar la app sin desinstalarla, y se perderían las partidas).
if [[ ! -f /keys/usagi-core.keystore ]]; then
  keytool -genkeypair -keystore /keys/usagi-core.keystore -storepass usagicore -keypass usagicore \
    -alias usagicore -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=usagi-core" >/dev/null 2>&1
fi
"$BT/apksigner" sign --ks /keys/usagi-core.keystore --ks-pass pass:usagicore --ks-key-alias usagicore \
  --out /out/app.apk "$W/aligned.apk"
"$BT/apksigner" verify /out/app.apk
