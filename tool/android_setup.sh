#!/bin/sh
# TermCode Android setup. The android/ folder ships complete (manifest with
# permissions, MainActivity env channel, gradle packaging, proot jniLibs), so
# normally you only need:  flutter pub get && flutter run
#
# This script stays for the case you REGENERATE android/ with
# `flutter create . --project-name termcode --platforms=android`: it re-applies
# the manifest permissions / cleartext localhost, re-pins targetSdk 28 and
# checks the jniLibs are still there.
M=android/app/src/main/AndroidManifest.xml
A=android/app/src/main/kotlin/com/example/termcode/MainActivity.kt
G=android/app/build.gradle.kts
L=android/app/src/main/jniLibs

[ -f "$M" ] || { echo "Run from the termcode folder (after flutter create)."; exit 1; }

if ! grep -q MANAGE_EXTERNAL_STORAGE "$M"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <application android:usesCleartextTraffic="true" android:extractNativeLibs="true"#' "$M"
  echo "patched $M"
else
  echo "$M: already patched"
fi

# The app must target API 28: Android 10+ blocks execve() of files in the
# app data dir for API 29+ targets, and the Ubuntu rootfs (proot) runs from
# /data/data. If regeneration reset targetSdk to the Flutter default, pin it.
if [ -f "$G" ] && grep -q 'targetSdk = flutter.targetSdkVersion' "$G"; then
  sed -i 's#targetSdk = flutter.targetSdkVersion#targetSdk = 28 // API 28 keeps the Ubuntu rootfs in /data/data executable#' "$G"
  echo "patched $G (targetSdk = 28)"
elif [ -f "$G" ] && grep -q 'targetSdk = 28' "$G"; then
  echo "$G: targetSdk already 28"
else
  echo "WARNING: $G has no targetSdk line — make sure it stays 28, or the Ubuntu terminal cannot run."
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
