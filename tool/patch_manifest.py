#!/usr/bin/env python3
"""Patch the CI-generated AndroidManifest.xml for Ruang Konektor Akun.

Adds the INTERNET permission, allows cleartext HTTP (so the app can also
reach a gateway on a local network address), and sets the app label.
Run from the repository root after the android/ folder has been generated.
"""
import pathlib
import sys

p = pathlib.Path("android/app/src/main/AndroidManifest.xml")
s = p.read_text(encoding="utf-8")

if "android.permission.INTERNET" not in s:
    s = s.replace(
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <uses-permission android:name="android.permission.INTERNET"/>',
    )
s = s.replace(
    'android:label="muse_konektor"',
    'android:label="Ruang Konektor Akun"',
)
if "usesCleartextTraffic" not in s:
    s = s.replace(
        'android:name="${applicationName}"',
        'android:name="${applicationName}"\n        android:usesCleartextTraffic="true"',
    )

p.write_text(s, encoding="utf-8")
print("AndroidManifest.xml patched")
sys.exit(0)
