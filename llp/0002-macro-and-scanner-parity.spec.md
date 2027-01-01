# LLP 0002: Macro and scanner parity

**Type:** Spec
**Status:** Draft
**Systems:** Macros, Scanner
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000, LLP 0001, LLP 0003

## Two implementations of the macro rules

The scanner re-implements the macros' naming and member rules on the syntax tree. It has its own copy of these rules, and it does not call the macro code for them. [Mirrored declarations](#mirrored-declarations) lists the copies.

So a change to which members a macro binds, or to how it names them, needs the same change in `scan-exports`. Examples are the `@JS` name override, the `on` prefix that `@Event` strips, and which properties `@Record` treats as fields. Without that change, the generated TypeScript types drift from the runtime.

`MacroScannerParityTests.swift` checks that `expand` and the scanners stay in sync on shared cases.

## Mirrored declarations

The scanner holds its own copy of each rule in the table below. A drift between the two copies changes the reported surface without failing any build.

A rule here is what the scanner reads to report the surface: which members a macro binds, how it names them, and what it reports for them, such as their types. When a change to a macro declaration in the table changes such a rule, make the same change in its scanner declaration. The scanner holds no copy of the code that a macro generates `[observed]`. So a change to only that code needs a change in the scanner only where the scanner follows the generated code. For example, `joiningViewProps` follows the order of `PropName.allCases` that `extendingPropNameEnum` generates `[observed]`.

Each macro declaration in the table has a `@ref` to this section. The macro files are in `apple/Sources/ExpoModulesMacrosCore`, and the scanner files are in `apple/Sources/ExpoModulesCLI`. The table gives each name without its argument labels.

| Macro declaration | Macro file | Scanner declaration | Scanner file |
| --- | --- | --- | --- |
| `JSFunction`, `JSProperty` | `Support/DecorateModuleBuilder.swift` | `SurfaceVisitor` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `JSConstructor` | `Support/JSConstructor.swift` | `SurfaceVisitor` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `RecordProperty`, `recordProperties` | `Macros/RecordMacro.swift` | `collectRecordProperties` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isRequired` | `Macros/RecordMacro.swift` | `isRequired` | `Commands/ScanExports/ExportedSurface.swift` |
| `validatedUnion` | `Macros/UnionMacro.swift` | `collectUnionMembers` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `validatedViewProps` | `Macros/ViewPropsMacro.swift` | `collectViewProps` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `underlyingFunctionType` | `Macros/ViewPropsMacro.swift` | `viewEventFunctionType` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `extendingPropNameEnum` | `Macros/ViewPropsMacro.swift` | `joiningViewProps` | `Commands/ScanExports/ResolveRefs.swift` |
| `genericArguments` | `Macros/ExpoViewMacro.swift` | `genericArgumentTypes`, `genericArgumentType` | `Core/DetectionVisitor.swift` |
| `validatedEvent` | `Macros/EventMacro.swift` | `makeEvent` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `EventDispatch` | `Macros/EventMacro.swift` | `ExportedEventDispatch` | `Commands/ScanExports/ExportedSurface.swift` |
| `defaultEventName`, `decapitalized` | `Macros/EventMacro.swift` | `defaultEventName`, `decapitalized` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `underlyingFunctionType` | `Macros/EventMacro.swift` | `underlyingFunctionType` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isVoidReturn` | `Macros/EventMacro.swift` | `isVoidEventReturn` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isVoidType` | `Macros/JSMacro.swift` | `isVoidType` | `Commands/ScanExports/TypeNode.swift` |
| `runsOnJavaScriptThread` | `Macros/JSMacro.swift` | `runsOnJavaScriptThread` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `hasConflictingMacro` | `Macros/JSClassMacro.swift` | `withoutJSClassOfSharedObjects` | `Commands/ScanPackages/ScanPackages.swift` |
| `jsNameArgument` | `Support/MacroHelpers.swift` | `stringArgument` | `Core/DetectionVisitor.swift` |
| `macrosModuleName`, `expoAttributeName` | `Support/MacroHelpers.swift` | `macrosModuleName`, `attributeName` | `Core/DetectionVisitor.swift` |
| `firstAttribute` | `Support/MacroHelpers.swift` | `firstAttribute` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `classListArgument` | `Support/MacroHelpers.swift` | `classListArgument` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `hasOption`, `isOptionBase` | `Support/MacroHelpers.swift` | `hasOption`, `isOptionBase` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `asyncVariantOption`, `asyncVariantName` | `Support/MacroHelpers.swift` | `asyncVariantName` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isStoredBinding`, `resolvedTypeAnnotation` | `Support/MacroHelpers.swift` | `isStoredBinding`, `resolvedTypeAnnotation` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `bindingIsSettable` | `Support/MacroHelpers.swift` | `isSettable` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `hasAsyncGetter` | `Support/MacroHelpers.swift` | `hasAsyncGetter` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isExcludedByModifier`, `isTypeLevel` | `Support/MacroHelpers.swift` | `isExcludedByModifier`, `isTypeLevel` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `inferredLiteralType` | `Support/MacroHelpers.swift` | `inferredLiteralType` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isOptionalType`, `optionalWrappedType` | `Support/MacroHelpers.swift` | `isOptionalType`, `optionalWrappedType` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isRuntimeParameter` | `Support/MacroHelpers.swift` | `takesRuntime` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `SpecifiedType` | `Support/MacroHelpers.swift` | `withoutSpecifiers` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `ThrowingKind` | `Support/MacroHelpers.swift` | `isThrowingClause` | `Commands/ScanExports/TypeNode.swift` |
| `isMainActorAttribute` | `Support/MacroHelpers.swift` | `isMainActorAttribute` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `isMainActorSharedObjectFunction`, `isMainActorSharedObjectInitializer` | `Support/MacroHelpers.swift` | `isMainActorSharedObjectFunction`, `isMainActorSharedObjectInitializer` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `globalActorsOfClass` | `Support/MacroHelpers.swift` | `withoutUnrelatedGlobalActors` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `firstFunctionType`, `containsFunctionType` | `Support/ClosureArguments.swift` | `containsFunctionType` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `storedViewPropertyProblem` | `Support/ViewMembers.swift` | `isUnboundStoredViewProperty` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `nonJavaScriptActorGlobalActorAttribute` | `Support/ViewMembers.swift` | `hasNonJavaScriptActorGlobalActor` | `Commands/ScanExports/SurfaceVisitor.swift` |
| `TupleTypeAliases` | `Support/TypeAliases.swift` | `TupleTypeAliases` | `Commands/ScanExports/TupleTypeAliases.swift` |
| `symbolKey`, `symbolArgument`, `wellKnownSymbolTypeNames` | `Support/JSMemberKey.swift` | `symbolArgument`, `wellKnownSymbolTypeNames` | `Core/DetectionVisitor.swift` |

A pair is in the table for one of these reasons `[observed]`:

- The comment of the scanner declaration, or the comment above its group, names the macro declaration, the macro, or the code that the macro generates.
- The two declarations have the same name, and they make the same checks or hold the same value.
- The scanner declarations `attributeName`, `hasNonJavaScriptActorGlobalActor` and `symbolArgument` have another name than the macro declarations `expoAttributeName`, `nonJavaScriptActorGlobalActorAttribute` and `symbolKey`, and no comment names those. The two declarations of each pair make the same checks.
- The scanner declaration `withoutJSClassOfSharedObjects` follows one rule of the macro declaration `hasConflictingMacro`: `@JSClass` adds nothing to a class that also has `@SharedObject`. Its comment says "as the macros treat it" and names no macro declaration. The two declarations don't make the same checks. `hasConflictingMacro` also reads `@ViewState`, and it reads only the attributes that are active whenever the `@JSClass` attribute is. `withoutJSClassOfSharedObjects` reads the detections of one platform walk.

The table holds only the rules that have a declaration on each side. Other scanner code follows a macro rule that has no declaration of its own, for example which members a macro rejects. The comment at that code says so. The table can also lack a pair that no comment names.

`tests/mirrored-declarations.test.js` checks that each name in the table is declared in its file, and that the `@ref` comments and the rows of the table match. It doesn't compare the two copies of a rule, and it doesn't find a pair that the table lacks.

When you add a rule to the scanner that copies a macro declaration, add a row here and a `@ref` at the macro declaration.

## Pre-filter

`scan-packages` and `scan-exports` only parse the files that pass the pre-filter, `MacroPrefilter` in `ExpoModulesCLI/Core/SourceScan.swift`. The pre-filter runs on every file that a whole-tree scan reads, which is far more than the scan parses, so it has to stay cheap.

The two commands build the pre-filter from the `macros` and `conformances` arguments of their `scanFiles` call. A new attribute or conformance that a scan must detect has to be in those arguments, and an attribute also needs a `DetectedMacro` case. Without them, the scan skips the files that use it and reports no error.

The scans have one exception. `scan-exports` also parses a skipped file that declares a class through which a `@SharedObject` or `@JSClass` class inherits (`plainClassesDeclaringSuperclasses` in `Commands/ScanExports/PlainClasses.swift`).

`expand` and `fix` build their own pre-filter, from the attribute names and the freestanding names of their `MacroExpander` (`expandSources` in `Commands/Expand/RunExpand.swift`) `[observed]`. They apply it to the files of a directory, and not to a file that is given by its path. They also parse skipped files that can declare a superclass of a `@JSClass` class, for the expand hints (`additionalHintTrees`).

## Expand hints

The compiler passes a macro only the conformances that a type doesn't have yet. `@JSClass` uses them to tell a root from a subclass, and a shared object from a class that can have the macro.

`expand` runs the macros in process and passes every conformance. So it sets `ExpandHints` (`ExpoModulesMacrosCore/Support/ExpandHints.swift`) from all the files that it expands, and `@JSClass` reads the hints. They are `nil` in the compiler and in the expansion tests.

Keep `expandHints(in:)` (`Commands/Expand/MacroExpander.swift`) in step with the macros that give a class a JavaScript class. `scripts/check-compile/JSClassErrors.swift` checks with the compiler that `@JSClass` reports a class below a shared object.

## Attributes inside `#if`

A type can have its macro inside an `#if` in its attribute list. [`README.md`](../README.md#attributes-inside-if) says what the macros and the scans do with such a type. The macros, the scans and `expand` each read the `#if` in another way.

### The macros

The compiler expands a macro only from the active clause. But the declaration and the lexical context that the macros get hold every clause.

The macros don't evaluate the conditions. The build configuration of a macro context has no answer for some of them, such as `canImport`, and `expand` has no build configuration at all. So the macros read the attributes of a type with the helpers in `Support/MacroHelpers.swift` that cover `#if`:

- `firstAttributeInAnyClause(named:)`, when `@JS` or `@Event` looks for the macro of its class. A match in any clause counts. Don't read the arguments of the result, because another clause can have the active attribute.
- `firstAttribute(named:activeWith:in:)`, when a class macro looks for a conflicting one. It returns only an attribute that is active whenever the class macro is. Without this limit, a macro that adds nothing because of a conflicting attribute could leave the class without bindings and without an error.
- `globalActorsOfClass()`, for the isolation. A global actor in an `#if` counts only when each class macro has the same global actor in the clauses around it.

The macros report two uses of `#if` as errors:

- A `@JS` attribute inside an `#if` (`diagnoseJSInIfConfig`). The class macros don't evaluate the condition around the attribute, so without the error the member would be omitted from JavaScript.
- On an `@ExpoModule`, `@SharedObject` or `@JSClass` class with `@JS` members, a global actor that applies with only some of the class macros (`diagnoseConditionalGlobalActor`). The binding of a member depends on the isolation of the class, and `@JS` checks the member without knowing which clause is active.

### The scans

The scans evaluate the clauses for each platform.

- `scan-packages` walks each file once for each platform, and once without a build configuration. A platform walk reads the attributes of the active clause, and the other walk reads those of every clause (`activeAttributes(in:)` in `Core/DetectionVisitor.swift`). So a declaration can have a detection for the same macro in more than one clause. The `platforms` of a class are the platforms whose walk reached its attribute.
- `scan-exports` gives each platform the attributes of its active clause. When the clauses give a type or an `@Event` a different surface, it reports the type or the event once for each, with its platforms (`attributeVariants(of:name:platforms:)` in `Commands/ScanExports/SurfaceVisitor.swift`). It leaves out a global actor whose `#if` clauses aren't also around the active macro (`withoutUnrelatedGlobalActors`, a pair in [Mirrored declarations](#mirrored-declarations)). It doesn't compare the class macros of the other clauses, as `globalActorsOfClass()` does `[observed]`.

The scans read an `@available` inside the `#if` in the same way. It applies on the platforms whose clause is active (`PlatformResolver` in `Commands/ScanExports/Availability.swift` for `scan-exports`, and `activeAttributes(in:)` for `scan-packages`).

### `expand`

`expand` has no build configuration, and swift-syntax doesn't expand a macro inside an `#if`. So `expand` replaces the first `#if` with a macro in the attribute list of a type with the attributes of its first clause that has a macro (`MacroAttributeRewriter` in `Commands/Expand/MacroExpander.swift`). It does the same for an `#if` with `@Event` in the attribute list of a property. A list with a macro outside the `#if` stays as it is. [`README.md`](../README.md#expand) lists how the result differs from what the compiler gets.

### Tests

The expansion tests can't cover a class macro inside an `#if`, because swift-syntax doesn't expand it. Check such a class macro with the fixtures in `scripts/check-compile`. `ConditionalAttributeErrors.swift` holds the uses of `#if` in an attribute list that must fail to type-check.

## Checked-in scan surface

`scripts/check-scan-exports.json` holds the surface that `scanExports` must report for its fixture. CI compares it with the output on macOS, Windows and Linux, so the generated types are the same on each OS.

When the `scan-exports` output changes on purpose, run `swift build`, then `node scripts/check-scan.js . --update .build/debug/ExpoModulesMacrosTool`, and review the diff.

## Open questions

1. **Why the scanner copies the rules.** `ExpoModulesCLI` depends on `ExpoModulesMacrosCore`, which holds the macro implementations ([LLP 0001](./0001-package-layout.decision.md#macro-implementations-in-a-library-target)). `SurfaceVisitor.swift` imports that module and calls `isUnconvertibleFreeFormType`, which is `public` for the scanner `[observed]`. The macro declarations in the table above are `internal` or `private`, so the scanner can't call them `[observed]`. No source says why the scanner has a copy of each of them, and not a `public` declaration that it calls.
