# VFDecrypt Asset Extractor

VFDecrypt Asset Extractor is a native macOS utility for working with encrypted iPhone firmware DMG files. It wraps a bundled `vfdecrypt` helper, decrypts a selected DMG using a hex key, mounts the decrypted image read-only, and copies asset-like files into an export folder.

The app was built for the OldOS project workflow, where it is useful for pulling classic iOS images, artwork, plists, sounds, and other resource files out of firmware root filesystem images.

## What It Does

- Accepts an encrypted `.dmg` path and vfdecrypt hex key.
- Uses the bundled `vfdecrypt` helper by default.
- Allows choosing a different `vfdecrypt` binary as an override.
- Writes temporary files inside the selected output folder, which helps on Macs where the system temp volume is low on space.
- Mounts the decrypted image read-only with `hdiutil`.
- Extracts common asset file types while preserving folder paths.
- Can optionally copy the full mounted filesystem.
- Includes an Open Folder button to jump straight to the export location in Finder.

## Build The App

From this repository root:

```sh
./build_app.sh
```

The built app is written to:

```text
dist/VFDecrypt Asset Extractor.app
```

The build script compiles the SwiftUI app, builds the bundled `vfdecrypt` helper, copies the helper script into the app bundle, and packages the app icon.

## Requirements

- macOS 13 or newer.
- Swift toolchain / Xcode command line tools.
- Homebrew OpenSSL headers and static library for building the bundled `vfdecrypt` helper.

At runtime, the bundled helper is statically linked against `libcrypto`, so the packaged app does not need Homebrew OpenSSL to run on the same architecture it was built for.

## Command Line Helper

The GUI uses this helper internally:

```text
vfdecrypt_extract_assets.sh
```

Example:

```sh
./vfdecrypt_extract_assets.sh \
  --dmg /path/to/encrypted.dmg \
  --key-file /path/to/key.txt \
  --out /path/to/output-folder
```

The helper will prefer a bundled `vfdecrypt` binary when it is placed beside the script inside the app bundle. You can also override it with:

```sh
VFDECRYPT=/path/to/vfdecrypt ./vfdecrypt_extract_assets.sh ...
```

## Credits

The bundled `vfdecrypt` source is based on the original VileFault/vfdecrypt tool.

Original vfdecrypt copyright credits from the source:

- Ralf-Philipp Weinmann
- Jacob Appelbaum
- Christian Fromme

The original vfdecrypt source is MIT-style licensed. The copyright and permission notice are preserved in:

```text
Helpers/vfdecrypt.c
```

The OldOS VFDecrypt Asset Extractor app adds the macOS SwiftUI wrapper, app packaging, icon, extraction workflow, and build scripts around that original decryptor.
