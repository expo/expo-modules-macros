# LLP 0005: Contracts with other packages

**Type:** Spec
**Status:** Draft
**Systems:** Package, Macros, Scanner, Build
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000, LLP 0001, LLP 0002

This document lists the contracts between this package and the packages in `expo/expo`. Each section says which side a change starts on, and what the other side then needs. Its text comes from `AGENTS.md` at commit `278c8b7` and from the comments in the files that it names `[observed]`.

## Macro declarations

The macro declarations live in `expo-modules-core` (`ios/Core/ExpoModulesMacros.swift` in `expo/expo`), as `#externalMacro(module: "ExpoModulesMacros", type: ...)`.

Adding a macro, renaming a macro type or changing a macro's signature needs a matching edit there.

The type must also be in `ProvidedMacro.all` in `ProvidedMacros.swift`, with the same attribute name and conformances as the declaration. The conformances are those of the extension role, and those that only the member role lists. The reason is that `expand` passes one list to both roles.

## Stand-ins in the compile check

`scripts/check-compile/Core.swift` holds stand-ins for the `expo-modules-core` symbols that the macro expansions of the compile check use, with copies of the parts below. A change to one of these in core needs the same change in that file:

- The `@ViewProps`, `@ExpoView`, `@SharedObject` and `@JSClass` declarations.
- `AnyViewProps` (`ios/Core/Views/v2/AnyViewProps.swift`).
- The requirements of the view protocols (`AnyNativeView.swift` and `AnyNativeSwiftUIView.swift` in the same directory).
- The requirements of `AnyJavaScriptClass`.
- The hooks of `SharedObject` (`ios/Core/SharedObjects/SharedObject.swift`).
- The event API that `@Event` calls: `_eventDispatcher` of `BaseModule` and `SharedObject`, and `_dispatch`, `_dispatchInline` and `_dispatchBlocking` of `EventDispatcher` (`ios/Core/Events/EventDispatcher.swift`).

## Generated code and core API

The generated code calls `expo-modules-core` API. An expansion that uses a new core symbol only works with a core version that has it.

## Scanner output versions

The output of each command has its own version, and the four change independently:

| Command | Swift constant | File |
| --- | --- | --- |
| `scan-packages` | `scanPackagesSchemaVersion` | `Commands/ScanPackages/ScanPackages.swift` |
| `scan-exports` | `scanExportsSchemaVersion` | `Commands/ScanExports/ExportedSurface.swift` |
| `expand` | `expandSchemaVersion` | `Commands/Expand/ExpandReport.swift` |
| `fix` | `fixSchemaVersion` | `Commands/Fix/RunFix.swift` |

When the output shape of a command changes in a way that breaks a consumer, bump its version and update the matching `SUPPORTED_*_SCHEMA_VERSION` constant in `src/types.ts`.

A new field that older consumers can ignore doesn't need a bump. Still update the mirror types in `src/types.ts`.

The TypeScript wrapper throws when the version of a report differs from its constant. `expo-modules-autolinking` gets the `scan-packages` report through the wrapper. When the call throws, it links only the modules declared in `expo-module.config.json`.

## Binary path

The path of the binary is part of the contract:

- `expo-modules-autolinking` resolves this package from `expo-modules-core` and passes `-load-plugin-executable <package>/apple/<binary>#ExpoModulesMacros` to the compiler.
- The scanner wrapper in autolinking uses the same path.
- `expo-modules-cli` uses `getScannerBinaryPath()`.

On Windows the binary is `ExpoModulesMacros.exe` in `@expo/modules-macros-win32-<arch>`. On Linux it is `ExpoModulesMacros` in `@expo/modules-macros-linux-<arch>`.

Renaming or moving a binary needs a matching change in `expo/expo`.

## Swift package product

A Swift package that declares or uses the macros depends on the `ExpoModulesMacrosPlugin` product. It builds the plugin from source, without the binary.

Renaming the product or the macro target, or moving `Package.swift`, needs a matching change in `expo/expo`. [LLP 0001](./0001-package-layout.decision.md) gives the reasons for the shape of the product.
