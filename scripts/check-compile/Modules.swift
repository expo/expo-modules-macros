// `@ExpoModule`, `@Event`, and `@JS` fixtures that `check-compile.js` compiles in each
// configuration, and whose metadata, decoration, and events `main.swift` checks at run time.

import Core

// A `~Copyable` payload for `@Event(.inline)` compile checks. It's `nonisolated`, so its conformance to
// `JavaScriptEncodable` isn't isolated to the main actor with `-default-isolation MainActor`: the event dispatcher
// encodes the payload on the JavaScript thread.
nonisolated public struct NonCopyablePayload: ~Copyable, Sendable, JavaScriptEncodable {
  public init() {}

  @JavaScriptActor
  public static func encode(
    _ value: borrowing Self,
    in runtime: borrowing JavaScriptRuntime
  ) throws -> JavaScriptValue {
    return try String.encode("noncopyable", in: runtime)
  }

  @JavaScriptActor
  public static func encode(
    _ value: borrowing Self,
    into slot: borrowing JavaScriptValue.Slot,
    in runtime: borrowing JavaScriptRuntime
  ) throws {
    try String.encode("noncopyable", into: slot, in: runtime)
  }
}

// A standalone `@ExpoModule` (no `Module` superclass) registering classes (including a generic
// specialization) and views, with `@JS` functions, properties, options, closures, tuples, runtime
// parameters, and symbol keys.
@ExpoModule(
  "KitchenSink",
  classes: [ChainRoot.self, Counter.self, GenericBox<Int>.self],
  views: [CardView.self, SliderView.self]
)
public final class KitchenSinkModule {
  public typealias Span = (start: Int, end: Int)

  @JS
  public var count: Int = 0

  @JS
  public lazy var lazyLabel: String = "lazy"

  @JS(.cached)
  public var cachedVersion: String {
    return "1.0"
  }

  @JS
  public func reset() {}

  @JS
  public func syncAdd(_ a: Int, _ b: Int = 1, tag: String?) throws -> Int {
    return a + b
  }

  @JS(.withAsync("computeAsync"))
  public func compute(_ x: Int) -> Int {
    return x * 2
  }

  @JS(.concurrent)
  public func loadConcurrent(_ id: String) async throws -> OptionalDefaultsRecord {
    return OptionalDefaultsRecord()
  }

  @JS
  public func withRuntime(_ label: String, in runtime: borrowing JavaScriptRuntime) -> String {
    return label
  }

  @JS
  public func withClosures(
    _ onDone: () -> Void,
    _ onValue: @Sendable (Int) throws -> String,
    _ onOptional: sending ((Int) -> Void)?,
    _ onAsync: (String) async throws -> Int
  ) {}

  @JS
  public func asyncWithClosure(_ onTick: (Int) -> Void) async {
    onTick(1)
  }

  @JS(.withAsync("runWithClosureAsync"))
  public func runWithClosure(_ onTick: (Int) -> Void) {
    onTick(1)
  }

  @JS
  public func nonThrowingTyped(_ value: (_: Int), _ extra: (_: OptionalDefaultsRecord)?) throws(Never) -> (_: Int) {
    return value
  }

  @JS
  public func rethrowingHelper(_ body: (() throws -> Int)? = nil) rethrows -> Int {
    return try body?() ?? 0
  }

  @JS(.withAsync("abortAsync"))
  public func abortSync() -> Never {
    fatalError("unreachable")
  }

  @JS
  public func abortOnlyAsync() async -> Never {
    fatalError("unreachable")
  }

  @JS
  public func `default`(`in` value: Int) -> Int {
    return value
  }

  @JS
  public func shift(_ span: Span, by delta: Int) -> Span {
    return (start: span.start + delta, end: span.end + delta)
  }

  @JS(symbol: .iterator)
  public func iterate() -> [Int] {
    return [1, 2, 3]
  }

  @JS(symbol: .asyncIterator)
  public func iterateAsync() async -> [Int] {
    return [1, 2, 3]
  }

  @JS(symbol: "app.token")
  public var appToken: String {
    return "tok"
  }

  @JS(symbol: .toStringTag, .cached)
  public var tag: String {
    return "KitchenSink"
  }
}

// An `@ExpoModule` inheriting from `Module` (`AnyModule & BaseModule`) with a `definition()`
// method (stamped with `@ModuleDefinitionBuilder` by the macro) and `@Event` dispatch modes.
@ExpoModule
public final class SubclassModule: Module, @unchecked Sendable {
  public func definition() -> ModuleDefinition {}

  @Event
  public var onPing: () -> Void

  @Event
  public var onProgress: (Int) -> Void

  @Event
  public var onOptions: (OptionalDefaultsRecord) -> Void

  @Event("customEvent", .inline)
  public var onCustom: (PayloadUnion) -> Void

  @Event(.blocking)
  public var onRange: ((start: Int, end: Int)) -> Void

  @Event(.inline)
  public var onNonCopyable: (consuming NonCopyablePayload) -> Void

  // Free-form payloads, which aren't `Sendable`, so the Swift 6 language mode needs them `sending`.
  @Event
  public var onInfo: (sending [String: Any]) -> Void

  @Event(.blocking)
  public var onItems: (sending [Any]?) -> Void

  @JS
  public func echo(_ value: PayloadUnion) -> PayloadUnion {
    return value
  }
}

// An explicitly `@MainActor`-isolated standalone `@ExpoModule`, exercising `nonisolated AnyModule`
// conformance and `nonisolated` synthesized witnesses under every compiler version.
@MainActor
@ExpoModule("MainActorOnly", classes: [Counter.self], views: [CardView.self])
public final class MainActorModule {
  @JS
  public func label() async -> String {
    return "main"
  }
}

// A `@SharedObject` with `@Event` and `@JS` members (including a symbol key).
@SharedObject
public final class EmitterObject: SharedObject, @unchecked Sendable {
  @Event
  public var onChange: (Int) -> Void

  @Event(.inline)
  public var onDone: () -> Void

  @JS(symbol: .toStringTag)
  public func tagName() -> String {
    return "EmitterObject"
  }
}

// A module with members written in JavaScript.
@ExpoModule
public final class ScriptModule {
  @JS
  public func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
    #script("return Math.min(Math.max(value, low), high);")
  }

  @JS(symbol: "app.describe")
  public var label: String {
    #script("return 'ScriptModule';")
  }
}

// A module whose functions have trailing parameters with default values, which JavaScript can leave out or pass as
// `undefined`.
@ExpoModule
public final class DefaultArgumentsModule {
  @JS
  public func sum(_ a: Int, _ b: Int = 5, _ c: Int? = 7) -> Int {
    return a + b + (c ?? 100)
  }
}

// Modules with the `.availableInWorklets` option, which core builds in worklet runtimes too: one with only the
// option, and one that inherits `Module` and has a name, the option and the other arguments.
@ExpoModule(.availableInWorklets)
public final class WorkletModule {
  @JS
  public func add(_ a: Double, _ b: Double) -> Double {
    return a + b
  }
}

@ExpoModule("NamedWorklet", .availableInWorklets, classes: [WorkletObject.self])
public final class NamedWorkletModule: Module, @unchecked Sendable {}

// Classes whose macro is inside `#if`. The compiler expands the attribute of the active clause, but the macros get every
// clause.
#if os(iOS)
@ExpoModule("ConditionalPhone")
#else
@ExpoModule("Conditional", classes: [ConditionalObject.self, ConditionalClass.self])
#endif
public final class ConditionalModule: Module, @unchecked Sendable {
  @JS
  public func greet() -> String {
    return "hello"
  }

  #if os(iOS)
  @Event("tap")
  #else
  @Event("click")
  #endif
  public var onPress: () -> Void
}

// The `@MainActor` in both clauses makes the function return a promise, and `@JSClass` in the other clause is no conflict.
#if os(iOS)
@MainActor
@JSClass
#else
@MainActor
@SharedObject
#endif
public final class ConditionalObject: SharedObject {
  @JS
  public func label() -> String {
    MainActor.assertIsolated()
    return "main"
  }
}

#if os(iOS)
@SharedObject
#else
@JSClass
#endif
public final class ConditionalClass {
  @JS
  public init(size: Int) {}

  @JS
  public func area() -> Int {
    return 1
  }
}

// The macros in two `#if`s, of which only one is active. Each macro must bind the members without knowing about the other.
#if os(iOS)
@SharedObject
#endif
#if os(macOS)
@JSClass
#endif
public final class SeparatelyConditionalClass {
  @JS
  public init(size: Int) {}
}

#if os(iOS)
@JSClass
#endif
#if !os(iOS)
@SharedObject
#endif
public final class SeparatelyConditionalObject: SharedObject {}

#if os(iOS)
@SharedObject
#endif
@JSClass
public final class PartlyConditionalClass {
  @JS
  public init(size: Int) {}
}
