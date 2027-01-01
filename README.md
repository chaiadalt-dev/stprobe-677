# STProbe

Android PoC harness for checking a Xiaomi content provider from a plain, unprivileged app on your own device.

Target in this version: `com.xiaomi.camera.parallelservice.provider.SpecialTypesProvider`

## What it does

* Runs as a normal app (UID `10xxx`) and declares **no permissions at all**.
* Queries a fixed list of authority paths (`/processing`, `/processing/0`, `/processing/1`, `/processing/12345`).
* Attempts `openFileDescriptor` on traversal-shaped paths (`../`, `%2e%2e`, encoded slashes) into `/etc/hosts`.
* Reads at most 64 bytes from an opened descriptor and records the hex prefix.
* Writes the transcript to the app's own external files dir and shows it on screen.
* Logs every line under tag `STPROBE` for `logcat` capture.

## What it deliberately does not do

* No write, insert, update or delete on any provider.
* No intents fired, no screens opened, no accounts touched.
* No absolute `/sdcard` paths -- output goes to `getExternalFilesDir(null)`.
* No raw value content in the transcript: column names and value lengths only.

## Results are only valid when

The app declares zero permissions. Confirm with `dumpsys package com.chai.stprobe` before reading any result.

## Build (on the device, Termux)

```sh
git clone https://github.com/chaiadalt-dev/stprobe-677.git
cd stprobe-677
export ANDROID_JAR=/system/framework/android.jar
bash build.sh
```

Needs `openjdk-17`, `aapt2`, `d8`, `apksigner`, `zipalign` and `zip`.

Output: `out/stprobe.apk`

## Install and run

```sh
cp out/stprobe.apk /sdcard/Download/
pm install -r out/stprobe.apk
am start -n com.chai.stprobe/.MainActivity
```

Collect the transcript:

```sh
cat /sdcard/Android/data/com.chai.stprobe/files/stprobe.txt
logcat -d -s STPROBE
```

## Reading the output

| Line | Meaning |
|---|---|
| `=== QUERY <uri>` | a query was attempted |
| `cursor=OK rows=N cols=N` | the provider returned a cursor |
| `cursor=null` | the provider returned nothing |
| `EX <ExceptionClass>: <msg>` | the call was rejected |
| `=== OPEN <uri>` | an open attempt was made |
| `pfd=OK fd=N statSize=N` | the descriptor opened -- inspect the hex |
| `pfd=null` | no descriptor returned |

A `SecurityException` is a **negative result**, not a finding. A cursor with rows returned to an unprivileged app is the interesting case, and the row content decides severity.

## Scope

Run this only against a device you own, with your own account signed in. The transcript carries no raw account data by design; keep it that way before sharing it anywhere.
