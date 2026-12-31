# LLP 0004: Portable Windows and Linux binaries

**Type:** Decision
**Status:** Draft
**Systems:** Build, Scanner
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000

## FoundationEssentials outside Apple platforms

Outside Apple platforms, `Sources` import `FoundationEssentials` instead of `Foundation` (`#if canImport(FoundationEssentials)`).

Full Foundation brings in ICU, which would add tens of megabytes to the statically linked binary.

So the sources don't use the APIs that only `Foundation` has: `FileHandle`, `NSRegularExpression`, `CharacterSet`, `FileManager.enumerator` and the `NSString` path methods. `Core/StandardStreams.swift` writes to stdout and stderr through the file descriptors. `scripts/check-portability.js` checks `apple/Sources/` for these.

## Static Swift runtime

The Windows and Linux binaries link the Swift runtime statically, with `-static-stdlib` passed to the compiler.

- On Windows, Swift has no stable ABI, and the scanner must also run without a Swift toolchain.
- On Linux, the binary must also run without a Swift toolchain, and must not depend on the version of one.

SwiftPM's `--static-swift-stdlib` has no effect on Windows, and on Linux it leaves the macro tool linked to the shared Swift runtime. So `scripts/build.js` passes the flag to the compiler directly.

On Windows, the static Swift concurrency runtime needs libdispatch and the blocks runtime. Nothing else links them when the tool doesn't use full Foundation, so `scripts/build.js` names them for the linker.

## glibc baseline on Linux

The Linux binaries link glibc and the GNU C++ runtime dynamically. So they need the glibc version that they were built against, or a newer one.

CI and the Publish workflow build them in the `swift:6.4.0-rhel-ubi9` image (glibc 2.34). The Linux workflow fails when the binary needs a newer glibc symbol than `MAX_GLIBC_VERSION`.

A change to the build image must keep the image, `MAX_GLIBC_VERSION` and the glibc version in the READMEs in sync.
