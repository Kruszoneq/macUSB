# wimlib (third-party module)

This folder contains the wimlib-imagex program that macUSB uses to split an oversized `install.wim` when it creates Windows USB media. It is a separate third-party program licensed under GPLv3 or later. It is not part of the MIT-licensed macUSB source code.

## Contents

| Path | Purpose |
| --- | --- |
| `source/wimlib-1.14.5.tar.gz` | Unmodified upstream source archive |
| `bin/wimlib-imagex` | Prebuilt universal (`arm64`, `x86_64`) program, unsigned |
| `BuildWimlib.sh` | Builds `bin/wimlib-imagex` from the source archive |
| `EmbedWimlib.sh` | Xcode build phase that copies and signs the program into the app |
| `COPYING`, `COPYING.GPLv3`, `COPYING.LGPL` | Upstream license files |
| `NOTICE.txt` | License and source notice shipped in the app |

## Pinned version

- Version: wimlib 1.14.5
- Source: https://wimlib.net/downloads/wimlib-1.14.5.tar.gz
- Source SHA-256: `84221a3abd5b91228f15f8e6065c335a336237b5738197b75bf419eea561a194`
- Unsigned `bin/wimlib-imagex` SHA-256: `9d114f42fd49d3fbcdebdc36fb78a4bfbf43915ff6b644052cac87bc6de38ad3`

## Build configuration

`BuildWimlib.sh` verifies the source archive checksum and builds each architecture separately with:

```text
./configure --host=<arch>-apple-darwin --disable-shared --enable-static \
    --disable-dependency-tracking --without-ntfs-3g --without-fuse \
    PKG_CONFIG=/usr/bin/true
CFLAGS / LDFLAGS: -isysroot <macOS SDK> -mmacosx-version-min=14.6
```

The libwim library is linked statically into the program, so the result depends only on `/usr/lib/libSystem.B.dylib`. The script checks this with `otool -L`, combines both architectures with `lipo`, and strips local symbols. `PKG_CONFIG=/usr/bin/true` satisfies a configure check; with ntfs-3g and FUSE disabled, no module is queried.

Regular Xcode builds do not compile wimlib. Run `BuildWimlib.sh` only when the pinned version changes, then update the version, checksums, `NOTICE.txt`, and the README Third Party Notices section.

## Embedding and signing

The `Embed wimlib-imagex` build phase of the macUSB target runs `EmbedWimlib.sh`. It copies the program to `macUSB.app/Contents/Library/Helpers/wimlib-imagex` and signs it with the target's signing identity, Hardened Runtime, and the code identifier `com.kruszoneq.macusb.thirdparty.wimlib-imagex`. The Release configuration adds a secure timestamp. The license files and `NOTICE.txt` are copied to `Contents/Resources/ThirdPartyLicenses/wimlib`.
