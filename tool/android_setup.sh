#!/bin/sh
# TermCode Android setup. The android/ folder ships complete (manifest with
# permissions, MainActivity env channel, gradle packaging, proot jniLibs), so
# normally you only need:  flutter pub get && flutter run
#
# This script stays for the case you REGENERATE android/ with
# `flutter create . --project-name termcode --platforms=android`: it re-applies
# the manifest permissions / cleartext localhost and checks the jniLibs are
# still there.
M=android/app/src/main/AndroidManifest.xml
A=android/app/src/main/kotlin/com/example/termcode/MainActivity.kt
L=android/app/src/main/jniLibs

[ -f "$M" ] || { echo "Run from the termcode folder (after flutter create)."; exit 1; }

if ! grep -q MANAGE_EXTERNAL_STORAGE "$M"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <application android:usesCleartextTraffic="true" android:extractNativeLibs="true"#' "$M"
  echo "patched $M"
else
  echo "$M: already patched"
fi

grep -q "termcode/env" "$A" \
  && echo "$A: env channel present" \
  || echo "WARNING: $A has no termcode/env channel (regenerated?) — restore it from git."

ok=1
for abi in arm64-v8a armeabi-v7a x86_64; do
  if [ -f "$L/$abi/libproot.so" ]; then
    echo "jniLibs/$abi: ok"
  else
    echo "WARNING: $L/$abi/libproot.so missing (Ubuntu terminal will not run)"
    ok=0
  fi
done
[ $ok = 1 ] || echo "Restore the jniLibs folder from the original zip."
