// Uses of `#if` in an attribute list that the macros must report. `check-compile.js` type-checks this file on its own and
// expects an error on each line after an `expect-error` comment, and on no other line. swift-syntax doesn't expand a macro
// inside `#if`, so the expansion tests can't show what a class macro reports there.

import Core

@ExpoModule
public final class ConditionalMember {
  #if os(macOS)
  // expect-error
  @JS
  #endif
  public func greet() {}
}

// `@JS` doesn't evaluate the condition, so the class must have the same isolation in both clauses.
#if os(macOS)
@SharedObject
#else
// expect-error
@MainActor
@SharedObject
#endif
public final class ConditionallyIsolated: SharedObject {
  @JS
  public func label() -> String {
    return ""
  }
}

// The isolation doesn't matter to a class without `@JS` members.
#if os(macOS)
@SharedObject
#else
@MainActor
@SharedObject
#endif
public final class ConditionallyIsolatedWithoutMembers: SharedObject {}

// The attributes of one clause are active together, so they conflict.
#if os(macOS)
@SharedObject
// expect-error
@JSClass
#endif
public final class Conflicting: SharedObject {}
