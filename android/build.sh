#!/bin/bash
set -eu
cd "$(dirname "$0")"
B="${BUILD_TOOLS:-$ANDROID_HOME/build-tools/35.0.0}"
A="${ANDROID_JAR:-$ANDROID_HOME/platforms/android-35/android.jar}"
export PATH="$JAVA_HOME/bin:$B:$PATH"
mkdir -p build/{classes,dex,libs} ../dist
for artifact in com/squareup/okhttp3/okhttp/4.12.0/okhttp-4.12.0 com/squareup/okio/okio-jvm/3.6.0/okio-jvm-3.6.0 org/jetbrains/kotlin/kotlin-stdlib/1.9.22/kotlin-stdlib-1.9.22; do
  file=build/libs/${artifact##*/}.jar
  test -s "$file" || curl -fsS "https://repo.maven.apache.org/maven2/$artifact.jar" -o "$file"
done
bash core.sh
aapt2 compile --dir res -o build/res.zip
aapt2 link -I "$A" --manifest AndroidManifest.xml -o build/base.apk build/res.zip
mkdir -p build/assets; cp ../core/OPUS-LICENSE build/assets/; (cd build && zip -q base.apk assets/OPUS-LICENSE)
javac -source 8 -target 8 -encoding UTF-8 -classpath "$A:build/libs/*" -d build/classes src/*.java
d8 --min-api 26 --lib "$A" --output build/dex build/classes/com/hypego/voicechat/*.class build/libs/*.jar
(cd build/dex && zip -q ../base.apk classes*.dex)
(cd build && zip -q base.apk lib/*/libhypevoice.so)
zipalign -P 16 -f 4 build/base.apk build/aligned.apk
key="$HOME/.android/hypevoice-debug.jks"
mkdir -p "$HOME/.android"
test -f "$key" || keytool -genkeypair -keystore "$key" -alias hypevoice -storepass android -keypass android -dname CN=HypeVoice -keyalg RSA -keysize 2048 -validity 10000
apksigner sign --ks "$key" --ks-pass pass:android --out ../dist/HypeVoice.apk build/aligned.apk
apksigner verify --verbose ../dist/HypeVoice.apk
