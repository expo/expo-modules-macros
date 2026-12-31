# LLP 0006: CI workflows

**Type:** Explainer
**Status:** Draft
**Systems:** Build
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000, LLP 0002, LLP 0004

This document says what each CI workflow checks. Its text comes from `AGENTS.md` at commit `278c8b7` `[observed]`. The workflow files are the source to check it against. When a workflow changes, change its section here in the same commit.

## macOS

`.github/workflows/macos.yml` does these steps in order:

1. It checks `FoundationEssentials` portability.
2. It runs `swift test`.
3. It starts `scripts/check-compile.js` with the debug tool as a background step. That script compiles and runs the expansions of the fixtures.
4. It runs the release build with `--require-universal`, and checks both binary slices.
5. It runs `pnpm run typecheck` and `pnpm test`.
6. It scans through the TypeScript wrapper with `scripts/check-scan.js`.
7. It waits for the compile check.

## Windows

`.github/workflows/windows.yml` runs on x64 and arm64. It does these steps in order:

1. It builds and tests the package.
2. It builds the release binary, and checks that the binary starts without the Swift runtime.
3. It packs the binary into its `platforms/` package, and checks the files and the `os` and `cpu` fields.
4. It installs that package.
5. It runs `pnpm test`.
6. It scans through the TypeScript wrapper with `scripts/check-scan.js`, which must find the executable in the installed package.

## Linux

`.github/workflows/linux.yml` runs on x64 and arm64, in the `swift:6.4.0-rhel-ubi9` image. It does the same steps as the Windows workflow. It also checks these:

- No Swift library is linked dynamically.
- The newest glibc symbol version that the binary needs (see [LLP 0004](./0004-portable-binaries.decision.md#glibc-baseline-on-linux)).
- The package keeps the executable bit.

## Same scan surface on every platform

On every platform, `check-scan.js` also requires `scanExports` to report the surface in `scripts/check-scan-exports.json` for its fixture. So the generated types are the same on each OS. See [LLP 0002](./0002-macro-and-scanner-parity.spec.md#checked-in-scan-surface).

## Swift Format

`.github/workflows/swift-format.yml` builds the pinned swift-format version and runs `pnpm run swift:lint`.

## LLP

`.github/workflows/llp.yml` runs `scripts/ref-check`.
