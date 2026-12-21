#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case "$(uname)" in
  Darwin) os=darwin; ext=dylib; JAVA_HOME=${JAVA_HOME:-$(/usr/libexec/java_home)} ;;
  Linux) os=linux; ext=so; JAVA_HOME=${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")} ;;
  *) exit 2 ;;
esac
c++ -O2 -shared -fPIC -std=c++17 -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/$os" core/android.cpp \
    build/core/libhvcore.a build/core/_deps/opus-build/libopus.a -o "$work/libhypevoice.$ext"
"$JAVA_HOME/bin/javac" -d "$work" android/src/{Core,Speech}.java android/tests/{CoreTest,SpeechTest}.java
for test in CoreTest SpeechTest; do
    "$JAVA_HOME/bin/java" -ea -Djava.library.path="$work" -cp "$work" "com.hypego.voicechat.$test"
done
