// Uses of `#script` that the macros must report, and Swift uses of members written in JavaScript. `check-compile.js`
// type-checks this file on its own and expects an error on each line after an `expect-error` comment, and on no other
// line. `#script` reads its place from the lexical context that the compiler passes, and a Swift use fails on the
// attribute that the class macro adds, so only the compiler can show these errors.

import Core

@SharedObject
public final class ScriptErrors: SharedObject {
  @JS
  public func format() -> String {
    #script("function () { return 'x'; }")
  }

  @JS
  public var count: Int {
    #script("function () { return 1; }")
  }

  // expect-error
  public func withoutJS() -> String { #script("function () { return 'x'; }") }

  @JS
  public func notOnlyStatement() -> String {
    _ = 1
    // expect-error
    #script("function () { return 'x'; }")
  }

  // expect-error
  @JS public let stored: String = #script("function () { return 'x'; }")

  @JS
  public var mixed: Int {
    get { #script("function () { return 1; }") }
    // expect-error
    set {}
  }

  public func useFromSwift() {
    // expect-error
    _ = format()
    // expect-error
    _ = count
  }
}

public struct Plain {
  // expect-error
  @JS public func outside() -> String { #script("function () { return 'x'; }") }
}

// expect-error
public func topLevel() -> String { #script("function () { return 'x'; }") }
