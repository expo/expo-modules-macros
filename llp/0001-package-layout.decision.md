# LLP 0001: Package layout

**Type:** Decision
**Status:** Draft
**Systems:** Package
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000, LLP 0005

## Manifest at the root

`Package.swift` is at the root of the repository, and the targets name their paths under `apple/`.

At the root, the identity of the package is `expo-modules-macros`. An `apple/` manifest would have the identity `apple`, which conflicts with other packages that keep their manifest in `apple/`.

A Swift package depends on this package by its path in `node_modules` or by the URL of the repository (see [Swift packages](../README.md#swift-packages) in the README). Moving `Package.swift` needs a matching change in `expo/expo` ([LLP 0005](./0005-contracts-with-other-packages.spec.md#swift-package-product)).

## Macro implementations in a library target

The macro implementations are in the library target `ExpoModulesMacrosCore`, not in the `.macro` target.

Two executables serve the macros: the `.macro` target `ExpoModulesMacros`, which Swift packages build from source, and `ExpoModulesMacrosTool`, which ships as the prebuilt binary and also holds the scanner CLI. A macro target can't be a dependency of an executable, so the code that both need is in a library.

The `.macro` target only runs the plugin server. So a Swift package that depends on the macros doesn't compile the CLI.

The `.macro` target lists the swift-syntax products of `ExpoModulesMacrosCore` again. When SwiftPM uses its prebuilt swift-syntax, it links the prebuilt library only for the products that the macro target itself depends on, and the link fails without them.

## Plugin product and its empty target

The library product `ExpoModulesMacrosPlugin` vends the macro target to Swift packages. It holds the empty target `ExpoModulesMacrosPlugin`, which depends on the macro target.

Two constraints give this shape:

- **The product name differs from the macro target's name.** SwiftPM already has a product named `ExpoModulesMacros` for the macro target.
- **The product doesn't hold the macro target directly.** When it does, Xcode passes the module map of `ExpoModulesMacrosCore`, which it builds for the host only, to the iOS target that depends on the product. The build then fails with `ExpoModulesMacrosCore.modulemap not found`.

Renaming the product or the macro target needs a matching change in `expo/expo`.

## Macro lookup by type name

`PluginServer.swift` runs the compiler plugin protocol with its own provider. It doesn't use `CompilerPlugin.main()`.

`CompilerPlugin.main()` finds a macro by comparing `String(reflecting:)` of each type with `<module>.<type>` from `#externalMacro`. `expo-modules-core` declares the macros with the module name `ExpoModulesMacros`. The macro types are in the module `ExpoModulesMacrosCore`, so the default lookup doesn't find them.

The provider resolves the macros of `ProvidedMacro.all` by type name, under the module name `ExpoModulesMacros`. It uses the `@_spi(PluginMessage)` API of swift-syntax. Both executables that serve the plugin use it.

## Test targets only in the repository

`Package.swift` declares the test targets only when `apple/Tests` exists. The published npm package leaves that directory out.
