// `@ExpoModule`, `@Event`, and `@JS` fixtures that `check-compile.js` compiles in each
// configuration, and whose metadata, decoration, and events `main.swift` checks at run time.

import Core

// A standalone `@ExpoModule` (no `Module` superclass) registering classes and views, with `@Event`
// dispatch modes and `@JS` functions, properties, options, closures, tuples, runtime parameters,
// and symbol keys.
@ExpoModule("KitchenSink", classes: [ChainRoot.self, Counter.self], views: [CardView.self, SliderView.self])
public final class KitchenSinkModule {
  public typealias Span = (start: Int, end: Int)

  @Event
  public var onPing: () -> Void

  @Event
  public var onProgress: (Int) -> Void

  @Event("customEvent", .inline)
  public var onCustom: (PayloadUnion) -> Void

  @Event(.blocking)
  public var onRange: ((start: Int, end: Int)) -> Void

  @JS
  public var count: Int = 0

  @JS
  public lazy var lazyLabel: String = "lazy"

  @JS(.cached)
  public var cachedVersion: String {
    return "1.0"
  }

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

  @JS(symbol: "app.token")
  public var appToken: String {
    return "tok"
  }

  @JS(symbol: .toStringTag, .cached)
  public var tag: String {
    return "KitchenSink"
  }
}

// A `@ExpoModule` inheriting from `Module` with a `definition()` method (stamped with
// `@ModuleDefinitionBuilder` by the macro).
@ExpoModule
public final class SubclassModule: Module, @unchecked Sendable {
  public override func definition() -> ModuleDefinition {}

  @JS
  public func echo(_ value: PayloadUnion) -> PayloadUnion {
    return value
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
