# LLP 0003: `#script` expansion and diagnostics

**Type:** Decision
**Status:** Draft
**Systems:** Macros
**Author:** Tomasz Sapeta
**Date:** 2026-12-31
**Related:** LLP 0000, LLP 0002

## Expansion

`#script` (`Macros/ScriptMacro.swift`) only expands to `fatalError`. It binds nothing.

The class macros (`@ExpoModule`, `@SharedObject` and `@JSClass`) find the members written in JavaScript in the class body and bind their scripts (`Support/ScriptMembers.swift`). They also mark the member unavailable in Swift, so nothing reaches the `fatalError`.

## Split of the diagnostics

`ScriptMacro` sees only its lexical context. That context has two limits:

- It leaves out bodies, accessors and initial values.
- It differs between compilers. Swift 6.4 passes the property of a getter or setter, and the compiler of Xcode 26.4 doesn't pass the same context.

So the two sides report different misuses:

- `ScriptMacro` reports only a use outside a binding class that every context shows, and a body that isn't one string literal.
- The class macros report the misuses in their body (`diagnoseScriptMembers`). They read the whole body, so they report them with any compiler.

Check a change to these diagnostics with `scripts/check-compile/ScriptErrors.swift`, also on the Xcode that CI pins.

## Positions in rebuilt members

When a member attribute macro adds an attribute to a member, swift-syntax rebuilds the member and expands its `#script` there. The rebuilt member isn't in the original file.

So `expand` maps the positions of those diagnostics back to the file (`RebuiltMacroExpansions` in `Commands/Expand/MacroExpander.swift`).

`assertMacroExpansion` doesn't do this mapping. So the tests of the `#script` diagnostics expand only `#script`.
