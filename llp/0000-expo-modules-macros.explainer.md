# LLP 0000: expo-modules-macros

**Type:** Explainer
**Status:** Draft
**Systems:** Package, Macros, Scanner, Build
**Role:** Root
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0001, LLP 0002, LLP 0003, LLP 0004, LLP 0005, LLP 0006, LLP 0007

## Overview

`expo-modules-macros` is the Swift compiler plugin that implements the macros declared by `expo-modules-core`, plus a source scanner CLI built into the same executable. `README.md` says what each macro does and how the plugin reaches the compiler. `AGENTS.md` holds the file layout, the commands and the conventions.

The documents in this directory record why the package is built the way it is. Code points to a section of them with a `@ref` comment. Read a section when you change the code that points to it.

## Systems

- **Package**: the SwiftPM manifest, its targets and its products. See [LLP 0001](./0001-package-layout.decision.md).
- **Macros**: the macro implementations in `apple/Sources/ExpoModulesMacrosCore`. See [LLP 0002](./0002-macro-and-scanner-parity.spec.md), [LLP 0003](./0003-script-diagnostics.decision.md) and [LLP 0007](./0007-react-native-names.decision.md).
- **Scanner**: the CLI in `apple/Sources/ExpoModulesCLI` (`scan-packages`, `scan-exports`, `expand`, `fix`). See [LLP 0002](./0002-macro-and-scanner-parity.spec.md).
- **Build**: the release binaries for macOS, Windows and Linux, and the CI workflows. See [LLP 0004](./0004-portable-binaries.decision.md) and [LLP 0006](./0006-ci-workflows.explainer.md).

Other packages rely on parts of all four. See [LLP 0005](./0005-contracts-with-other-packages.spec.md).

## Provenance

The documents LLP 0001 to LLP 0006 hold text from `AGENTS.md` at commit `278c8b7`, from `README.md` and from the comments in the files that they name `[observed]`. The section LLP 0002#attributes-inside-if holds text from `AGENTS.md` at commit `3c38443`. They add no rationale that those sources don't state.

## How this directory works

This directory follows [Linked Literate Programming](https://github.com/ccheever/llp) (v0.5.2):

- A document has a permanent number and keeps its path. Its `Status` line says whether it is current.
- `llp/current/` links the documents in work. `llp/foundation/` links the documents that are `Active` and that every change must respect.
- A `@ref LLP NNNN#anchor` comment in the code names the section that governs the code below it. The anchor is the slug of a heading.
- A `@ref` can also name a file of the repository, as in `@ref README.md#anchor`. A relation in brackets after the target, such as `[tests]`, says how the code relates to the section.
- `scripts/ref-check` fails when a `@ref` or a link in `current/` or `foundation/` doesn't resolve. It doesn't read the links and the `LLP NNNN#anchor` texts in Markdown files. `tests/llp-links.test.js` checks those in the documents, in `AGENTS.md` and in `README.md`.
