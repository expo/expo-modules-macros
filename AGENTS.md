# AGENTS.md

`expo-modules-macros` is the Swift compiler plugin that implements the macros declared by `expo-modules-core`, plus a source scanner CLI built into the same executable. Read `README.md` first for what each macro does and how the plugin reaches the compiler.

## Design documents (LLP)

The reasons behind the design are in numbered documents in `llp/` ([Linked Literate Programming](https://github.com/ccheever/llp)). `llp/0000-expo-modules-macros.explainer.md` is the entry point.

- Before a change, read the documents that `llp/foundation/` and `llp/current/` link, as far as they cover the area of the change.
- A comment `@ref LLP NNNN#anchor` in the code names the section that governs the code below it. Read that section before you change the code. When the code and the section no longer agree, update the section, or update or remove the `@ref`, in the same commit.
- Add a `@ref` only where the code implements a decision that a document records and that the code alone doesn't show. Write the gloss after ` -- `. A `@ref` can also name a file of the repository (`@ref README.md#anchor`), and a test names what it checks with `[tests]` after the target.
- Record a new design decision in the document that covers its topic, or in a new document with the next free number and the metadata header of the existing ones. Numbers are never reused, and a document is never renamed.
- Run `python3 scripts/ref-check` after a change to a `@ref`, to a heading in `llp/`, or to the links in `llp/current/` and `llp/foundation/`. It doesn't read the links and the `LLP NNNN#anchor` texts in Markdown files: `tests/llp-links.test.js` checks those in the documents, in this file and in `README.md`.

## Layout

- `Package.swift`: the SwiftPM package, at the root, with the target paths under `apple/`. The `ExpoModulesMacrosPlugin` library product vends the macro target to Swift packages through a target of the same name. The test targets are declared only when `apple/Tests` exists. LLP 0001 gives the reasons for this layout.
- `apple/Sources/ExpoModulesMacrosCore`: the macro implementations, in a library target so that both executables below can link them. `Macros/` holds one file per macro, and `Support/` the code that several macros share. `ProvidedMacros.swift` lists every macro with its attribute name and conformances in `ProvidedMacro.all`. `PluginServer.swift` runs the compiler plugin protocol with a provider that resolves the macros of `ProvidedMacro.all` by type name (LLP 0001#macro-lookup-by-type-name).
- `apple/Sources/ExpoModulesMacros`: the `.macro` target that the `ExpoModulesMacrosPlugin` product vends to Swift packages. It only runs the plugin server, so Swift packages don't compile the CLI.
- `apple/Sources/ExpoModulesMacrosPlugin`: an empty target that the `ExpoModulesMacrosPlugin` product holds in place of the macro target, which it depends on. Don't remove it (LLP 0001#plugin-product-and-its-empty-target).
- `apple/Sources/ExpoModulesMacrosTool`: the executable that ships as `apple/ExpoModulesMacros` and in the Windows and Linux packages. `main.swift` runs the plugin server without arguments and sends any invocation with arguments to the CLI.
- `apple/Sources/ExpoModulesCLI`: the library behind the command-line tool. `CLI.swift` parses the arguments, `Commands/` holds one directory per subcommand (`ScanPackages/` for autolinking, `ScanExports/` for type generation, `Expand/` for `expand`, with `MacroExpander.swift`, which runs the macros in process, and `Fix/` for `fix`, which applies the Fix-Its that `expand` reports), and `Core/` holds the shared parsing, `#if` evaluation and output.
- `apple/Sources/ExpoModulesOptimized`: declarations for the `@OptimizedFunction` macro.
- `apple/Tests`: `ExpoModulesMacrosTests` (expansion tests and `MacroScannerParityTests.swift`, which cross-checks macro diagnostics against `scan-exports` and `scan-packages`) and `ExpoModulesCLITests`.
- `llp/`: the design documents (see "Design documents (LLP)" above). The npm package leaves them out.
- `platforms/`: the Windows packages `@expo/modules-macros-win32-x64` and `-arm64`, and the Linux packages `@expo/modules-macros-linux-x64` and `-arm64` (a `package.json` with `os` and `cpu`, plus `libc` on Linux, a README and a copy of `LICENSE`). The Publish workflow runs `scripts/set-platform-versions.js` to give them the version of this package. Their `ExpoModulesMacros.exe` (Windows) or `ExpoModulesMacros` (Linux) is written there by `pnpm run build` on that platform and isn't committed.
- `apple/PodTests`: a stub test so that `expo/expo` native tests can install this package as a pod. Do not add real tests here.
- `src/`: the TypeScript wrapper around the scanner CLI (`index.ts`), platform binary resolution (`binary.ts`), the `expo-modules-macros` bin entry (`cli.ts`), and `types.ts`, which mirrors the Swift `Codable` output types by hand.
- `tests/`: Node unit tests (`wrapper.test.js`, `portability.test.js`, and `mirrored-declarations.test.js`, which checks the table in LLP 0002#mirrored-declarations against the sources, and `llp-links.test.js`, which checks the links and section names in the documents, in this file and in `README.md`) run with `pnpm test`.
- `scripts/build.js` (`pnpm run build`): builds the release binaries: the universal macOS `apple/ExpoModulesMacros` (committed and published; accepts `--require-universal` to fail instead of falling back to one slice when Rosetta is unavailable), and on Windows and Linux `platforms/win32-<arch>/ExpoModulesMacros.exe` or `platforms/linux-<arch>/ExpoModulesMacros` for the host architecture (not committed; published in that package).
- `scripts/swift-format.js` (`pnpm run swift:format`, `pnpm run swift:lint`): runs swift-format on the `.swift` files that Git tracks or doesn't ignore, with the configuration in `.swift-format`, and warns when the local version differs from `SWIFT_FORMAT_VERSION` in `.github/workflows/swift-format.yml`.
- `scripts/check-portability.js` (`pnpm run check:portability`): checks `apple/Sources/` for unguarded `import Foundation` and `Foundation`-only APIs (`FileHandle`, `NSRegularExpression`, `CharacterSet`, `NSString`, `.enumerator(`) that break Linux and Windows `FoundationEssentials` builds.
- `scripts/ref-check` (`python3 scripts/ref-check`): an unchanged copy of the checker of LLP v0.5.2 (its license is in `scripts/ref-check.LICENSE`). The `@ref` comments in it name the documents of the LLP repository, not those in `llp/`. It fails when a `@ref`, or a link in `llp/current/` or `llp/foundation/`, doesn't resolve, or when the metadata header of a document is incomplete.
- `scripts/check.js` (`pnpm run check`): runs the local verification sequence (portability lint, the LLP reference check when Python is installed, `swift:lint`, `swift build`, `swift test`, `check-compile.js` on macOS unless `--skip-compile` is passed, `typecheck`, `build:ts`, `node --test "tests/**/*.test.js"`, and `check-scan.js . --binary <debug-bin>`).
- `scripts/check-compile.js` (macOS only): compiles the `@ViewProps`, `@ExpoView`, `@SharedObject`, `@JSClass`, `@Record`, `@Union`, `@ExpoModule`, `@Event` and `@JS` expansions of the fixtures in `scripts/check-compile` with `swiftc` and a given plugin binary, for macOS 13.4 (the lowest macOS of core, so that code that needs a newer system fails), and runs them, without a default isolation, with library evolution (also building a client from the `.swiftinterface`), and with `-default-isolation MainActor`. Warnings fail it. `Core.swift` holds stand-ins for the core and JSI symbols that the expansions use (with a copy of core's `Mutex` backport, because the `Mutex` of Synchronization needs macOS 15.0), `Props.swift` the props structs, `Views.swift` the UIKit and SwiftUI views, `SharedObjects.swift` the shared object classes, `JSClasses.swift` the `@JSClass` classes, `JSClassErrors.swift` the `@JSClass` classes, `ScriptErrors.swift` the uses of `#script` and `ConditionalAttributeErrors.swift` the uses of `#if` in an attribute list that must fail to type-check (each after an `// expect-error` line), `Records.swift` the `@Record` types, `Unions.swift` the `@Union` enums, `Modules.swift` the `@ExpoModule`, `@Event` and `@JS` fixtures, and `main.swift` checks the decoded and reset values, the views, the JavaScript class chains, records, unions, modules, events and the members written in JavaScript at run time.

## Commands

Swift 6.2 is required (Xcode 26 or newer on macOS). The package manager is pnpm, at the version in `packageManager` in `package.json`.

```sh
pnpm run check               # full local validation (pass --skip-compile to skip check-compile.js)
swift build                  # debug build
swift test                   # all Swift tests
pnpm install                 # TypeScript dependencies
pnpm run typecheck           # TypeScript wrapper
pnpm test                    # compile TypeScript and run Node unit tests
pnpm run build               # release binary (slow; on macOS uses Rosetta for x86_64)
pnpm run swift:format        # format the Swift sources in place
pnpm run swift:lint          # check the formatting, as CI does
pnpm run check:portability   # check FoundationEssentials guards in apple/Sources/
python3 scripts/ref-check    # check the @ref comments and the documents in llp/
node scripts/check-compile.js .build/debug/ExpoModulesMacrosTool  # compile and run expansions (macOS, after swift build)
node scripts/check-scan.js . --binary .build/debug/ExpoModulesMacrosTool  # end-to-end wrapper scan against the debug tool
```

CI runs the macOS, Windows (x64 and arm64), Linux (x64 and arm64), Swift Format and LLP workflows in `.github/workflows/`. LLP 0006 says what each one checks. When you change a workflow, update its section there. Code in `Sources` and `Tests` must not assume Apple platforms or POSIX paths.

## Portable binaries

LLP 0004 gives the reasons for these rules.

- Outside Apple platforms, `Sources` import `FoundationEssentials` instead of `Foundation` (`#if canImport(FoundationEssentials)`). Don't use APIs that only `Foundation` has (`FileHandle`, `NSRegularExpression`, `CharacterSet`, `FileManager.enumerator`, `NSString` path methods); `Core/StandardStreams.swift` writes to stdout and stderr.
- The Windows and Linux binaries link the Swift runtime statically, with `-static-stdlib` passed to the compiler. SwiftPM's `--static-swift-stdlib` doesn't do this for the macro tool.
- The Linux binaries need the glibc version they were built against or a newer one. A change to the build image (`swift:6.4.0-rhel-ubi9`, glibc 2.34) must keep the image, `MAX_GLIBC_VERSION` in the Linux workflow and the glibc version in the READMEs in sync.

## Conventions

- swift-format formats the Swift sources. After you change Swift code, run `pnpm run swift:format` and then `pnpm run swift:lint`, which also reports the rules that the formatter doesn't fix. `.swift-format` is a copy of the configuration in `expo/expo`, so keep the two the same. Each repository pins its own swift-format version.
- The scripts run the swift-format on `PATH`, or on macOS the one in Xcode when there is none. CI builds the version in `SWIFT_FORMAT_VERSION` (`.github/workflows/swift-format.yml`, also named in the README), which can format differently from the one in Xcode. When CI reports a finding that the local lint doesn't, fix it as CI reports it.
- Write new doc comments as `///` line comments, not `/** */` blocks.
- Tests use Swift Testing (`import Testing`, `@Test`) with backtick-quoted descriptive names, for example ``func `Prunes .build, Pods, .git, and node_modules directories`()``.
- Macro tests compare full expansions with `assertMacroExpansion` from `SwiftSyntaxMacrosGenericTestSupport`, using `indentationWidth: .spaces(2)`. Each test file wraps it in a local `assertExpansion` helper that passes `recordIssue` (`IssueRecording.swift`) as the failure handler. `assertMacroExpansion` counts diagnostic `line` numbers from line 1 of `originalSource`, so any leading blank line or `import` shifts every expected `line` in `DiagnosticSpec`.
- CLI tests reach internal API with `@testable import ExpoModulesCLI`. Do not make its types `public` only for tests.
- `@JS` applies to functions, properties and initializers. Do not write code or comments that assume it marks only functions.
- Code comments describe the code as it is. Do not refer to open PRs, branches or planned work.

## Changing macros

- The scanner re-implements the macros' naming and member rules on the syntax tree, in its own copies. When a macro changes which members it binds or how it names them, change `scan-exports` to match (LLP 0002#two-implementations-of-the-macro-rules). LLP 0002#mirrored-declarations lists the macro declarations that have a copy in the scanner, as far as they are known.
- The expansion tests compare text, so they don't show whether the generated code compiles. After a change to the code that `@ViewProps` or `@ExpoView` generates, or to the class hooks and conformances that `@SharedObject` or `@JSClass` generates, run `swift build` and `node scripts/check-compile.js .build/debug/ExpoModulesMacrosTool`. A new case that the generated code must handle gets a props struct in `scripts/check-compile/Props.swift`, a view in `Views.swift`, a shared object class in `SharedObjects.swift` or a `@JSClass` class in `JSClasses.swift`, and a check in `main.swift` when its values matter.
- `expand` sets `ExpandHints` because it passes every conformance to a macro. Keep `expandHints(in:)` (`Commands/Expand/MacroExpander.swift`) in step with the macros that give a class a JavaScript class (LLP 0002#expand-hints).
- The compiler expands a macro inside an `#if` in an attribute list only from the active clause, but the declaration and the lexical context that the macros get hold every clause. So read the attributes of a type with the helpers in `Support/MacroHelpers.swift` that cover `#if`: `firstAttributeInAnyClause(named:)` when `@JS` or `@Event` looks for the macro of its class, `firstAttribute(named:activeWith:in:)` when a class macro looks for a conflicting one, and `globalActorsOfClass()` for the isolation. The scans evaluate the clauses for each platform instead. swift-syntax doesn't expand a macro inside `#if`: `expand` replaces the `#if` with one clause (`MacroAttributeRewriter`), and the expansion tests can't cover it, so check such a class macro with the fixtures in `scripts/check-compile` (LLP 0002#attributes-inside-if).
- `#script` only expands to `fatalError`, and the class macros bind the scripts and report most misuses. Read LLP 0003 before you change `ScriptMacro`, `Support/ScriptMembers.swift`, or the `#script` diagnostics, and check the change with `scripts/check-compile/ScriptErrors.swift` on the Xcode that CI pins too.
- When the `scan-exports` output changes on purpose, update `scripts/check-scan-exports.json`: run `swift build`, then `node scripts/check-scan.js . --update .build/debug/ExpoModulesMacrosTool`, and review the diff. CI compares it with the output on macOS, Windows and Linux.
- `scan-packages` and `scan-exports` only parse files that pass the pre-filter (`MacroPrefilter` in `ExpoModulesCLI/Core/SourceScan.swift`). A new attribute or conformance that they must detect has to be added to the `macros` and `conformances` arguments of the `scanFiles` calls (an attribute also needs a `DetectedMacro` case), or files that use it are skipped without an error (LLP 0002#pre-filter).
- A new macro needs: the implementation in `apple/Sources/ExpoModulesMacrosCore/Macros`, an entry in `ProvidedMacro.all` in `ProvidedMacros.swift` (with the attribute name and the conformances of its declaration), an expansion test file, the `#externalMacro` declaration in `expo-modules-core`, and an entry in the macro list in `README.md`.

### Impact map

| When you change... | Also check or update... | Verify with... |
| --- | --- | --- |
| Macro codegen (`ExpoModulesMacrosCore/Macros/`) | `scripts/check-compile/` fixtures and `main.swift` | `swift test` and `node scripts/check-compile.js .build/debug/ExpoModulesMacrosTool` |
| Macro naming, member binding, or validation rules | `Commands/ScanExports/` (`SurfaceVisitor.swift`, `ResolveRefs.swift`), `Commands/ScanPackages/`, `MacroScannerParityTests.swift`, `scripts/check-scan-exports.json` | `swift test` and `node scripts/check-scan.js . --binary .build/debug/ExpoModulesMacrosTool` |
| Macro attribute names, signatures, or conformances | `ProvidedMacros.swift`, `Commands/Expand/MacroExpander.swift` (`expandHints`), `Core/SourceScan.swift` (`DetectedMacro`), `scripts/check-compile/Core.swift`, `expo-modules-core` (`ExpoModulesMacros.swift`), `README.md` | `pnpm run check` |
| Scanner or CLI JSON output shapes (`ScanPackages`, `ScanExports`, `Expand`, `Fix`) | Matching `schemaVersion` constant (if breaking), `src/types.ts`, `src/index.ts`, `tests/wrapper.test.js`, `scripts/check-scan-exports.json` | `pnpm run check` |
| Any file under `apple/Sources/` | `FoundationEssentials` guards and formatting | `pnpm run check:portability`, `pnpm run swift:format`, `pnpm run swift:lint` |
| Code below a `@ref`, a heading in `llp/`, or a link in `llp/current/` or `llp/foundation/` | The section that the `@ref` names, and the table in LLP 0002#mirrored-declarations | `python3 scripts/ref-check` and `pnpm test` |

## Contracts with other packages

The contracts with the packages in `expo/expo` are below. LLP 0005 has the details of each one. Read its section before you change one.

- **Macro declarations** live in `expo-modules-core` as `#externalMacro(module: "ExpoModulesMacros", type: ...)`. Adding a macro, renaming a macro type or changing a macro's signature needs a matching edit there and in `ProvidedMacro.all`. `scripts/check-compile/Core.swift` copies core declarations and API, so a change to them in core needs the same change there.
- **Generated code calls `expo-modules-core` API.** An expansion that uses a new core symbol only works with a core version that has it.
- **Scanner output is versioned**, one `schemaVersion` for each command. A change that breaks a consumer needs a bump of that version and of the matching `SUPPORTED_*_SCHEMA_VERSION` constant. Any change to the shape needs an update of the mirror types in `src/types.ts`.
- **The binary path** (`apple/ExpoModulesMacros`, and the binaries in the `platforms/` packages) and **the Swift package product** (`ExpoModulesMacrosPlugin`, the macro target name, the place of `Package.swift`) are fixed names. Renaming or moving one needs a matching change in `expo/expo`.

## Releases

- Do not rebuild or commit the binary under `apple/` in a feature change. Only the **Publish** workflow (`.github/workflows/publish.yml`, manual) rebuilds it, and it commits the result as `Release vX.Y.Z` after the npm publish succeeds. It also builds the Windows and Linux binaries and publishes them in the `platforms/` packages, with the same version. Before it publishes anything, it installs each binary from its packed package and scans through the TypeScript wrapper with `scripts/check-scan.js`.
- Do not edit the `version` in `package.json` by hand. The Publish workflow bumps it.
- The workflows install dependencies and run scripts with pnpm, but they pack, version and publish with npm (`npm pack`, `npm version`, `npm publish`), because the packages use npm trusted publishing (OIDC). Keep those commands on npm.
- Commit and PR titles are short and imperative, with code identifiers in backticks, for example ``Report `@Union` types in `scan-exports` ``.

## Installed copies

In `node_modules`, a CocoaPods build runs the prebuilt binary `apple/ExpoModulesMacros` (on Windows and Linux, the binary from `@expo/modules-macros-<platform>-<arch>`); editing the Swift sources there has no effect. Macro and scanner fixes belong in this repository and ship in a new release. The TypeScript wrapper ships compiled in `build/`, since `src/` is not published.
