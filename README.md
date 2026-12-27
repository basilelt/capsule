# Capsule

A small native macOS app that runs Android on Apple Silicon with the Google Play Store and optional root.

Capsule is a front end for Google's own Android Emulator. It downloads the emulator and a Google Play arm64 system image from Google, creates the virtual device, starts and stops it, and can root it with Magisk.

## What it does

- Downloads the Android Emulator, platform-tools and the Android 14 Google Play arm64 image straight from Google. You read and accept Google's licenses in the app.
- Creates one virtual device and starts it without snapshots, to save disk.
- Roots the device with Magisk by patching a copy of the boot ramdisk. Google's image is left untouched, so "Remove root" restores the stock boot.
- Installs an APK when you drop it on the window.
- Keeps everything in `~/Library/Capsule`. "Remove all data" deletes it.

Disk use is about 6 GB after install and first boot. The app itself is under 1 MB.

## What it does not do

- No key mapping or gamepad layer.
- A rooted emulator fails Play Integrity, so some banking apps and games refuse to run.
- The device window is the emulator's own window.

## Requirements

- Apple Silicon Mac, macOS 14 or later
- 8 GB of free disk space
- Xcode, to build

## Build

```bash
./scripts/bundle.sh
```

```bash
./scripts/dmg.sh
```

Set `CODESIGN_IDENTITY` to a Developer ID Application identity to sign, and `NOTARY_PROFILE` to a `notarytool` keychain profile to notarize the disk image. Without them the app is signed ad hoc.

If `xcode-select` points at the Command Line Tools, prefix the commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## Rooting

Press "Root with Magisk…" while Android is running. Capsule downloads Magisk and its `avd_patch.sh` script from the Magisk repository at a pinned tag, checks their SHA-256, patches the ramdisk and restarts Android. Two steps then remain inside Android:

1. In the Magisk app, accept "Requires additional setup". Android reboots once.
2. Grant root per app in Magisk > Superuser > +. Add "Shell" to use `su` over adb.

## Command line

The same binary has a small command-line mode for scripting and debugging:

```bash
build/Capsule.app/Contents/MacOS/Capsule --cli status
```

Commands: `catalog`, `status`, `avd`, `start`, `stop`, `root`, `unroot`, `apk <file>`. Installing is only available in the app, because it requires accepting Google's licenses.

## Third-party software

Capsule does not redistribute any of the following. They are downloaded on your Mac from their publishers.

- Android Emulator, platform-tools and system images: Google, under the Android SDK license terms shown in the app.
- Magisk: topjohnwu and contributors, GPL-3.0.
