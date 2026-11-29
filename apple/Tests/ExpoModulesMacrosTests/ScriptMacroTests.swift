import ExpoModulesMacrosCore
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosGenericTestSupport
import Testing

private let scriptMacroSpecs: [String: MacroSpec] = [
  "JS": MacroSpec(type: JSMacro.self),
  "script": MacroSpec(type: ScriptMacro.self),
  "ExpoModule": MacroSpec(type: ExpoModuleMacro.self, conformances: ["AnyModule"]),
  "SharedObject": MacroSpec(type: SharedObjectMacro.self),
  "JSClass": MacroSpec(
    type: JSClassMacro.self,
    conformances: ["AnyJavaScriptClass", "AnySharedObject", "JavaScriptDecodable"]
  ),
]

/// Only `#script`, for its diagnostics. A class macro that adds an attribute to a member makes the macro
/// system rebuild the member, and `assertMacroExpansion` then reports the positions of the diagnostics of
/// `#script` in the rebuilt member. `expand` maps them to the file (see `ExpandTests`). The attributes of
/// the classes and members stay in the source, so the lexical context of `#script` still shows them.
private let scriptOnlySpecs: [String: MacroSpec] = [
  "script": MacroSpec(type: ScriptMacro.self)
]

/// Only `@JS`, for its diagnostics on a member written in JavaScript, at the top level, where no class
/// macro rebuilds the declaration (see `JSRuntimeParameterTests`). `#script` stays in the source.
private let jsOnlySpecs: [String: MacroSpec] = [
  "JS": MacroSpec(type: JSMacro.self)
]

private func assertExpansion(
  _ original: String,
  expandedSource expected: String,
  diagnostics: [DiagnosticSpec] = [],
  macroSpecs: [String: MacroSpec] = scriptMacroSpecs,
  fileID: StaticString = #fileID,
  filePath: StaticString = #filePath,
  line: UInt = #line,
  column: UInt = #column
) {
  assertMacroExpansion(
    original,
    expandedSource: expected,
    diagnostics: diagnostics,
    macroSpecs: macroSpecs,
    indentationWidth: .spaces(2),
    failureHandler: recordIssue,
    fileID: fileID,
    filePath: filePath,
    line: line,
    column: column
  )
}

private let outsideBindingClassMessage =
  "#script works only in a @JS member of an @ExpoModule, @SharedObject or @JSClass class, whose macro binds the script to JavaScript"

private let placementMessage =
  "#script must be the only statement of the body of a @JS function, or of the getter or setter of a @JS property. The script replaces the whole member in JavaScript, so the member can't run Swift code too"

@Suite("#script")
struct ScriptMacroTests {
  @Test
  func `Shared object members written in JavaScript bind the functions that their scripts evaluate to`() {
    assertExpansion(
      #"""
      @SharedObject
      public final class Playlist: SharedObject {
        @JS
        var titles: [String] { [] }

        /// Joins the titles with the separator.
        @JS
        func format(separator: String) -> String {
          #script("""
            function (separator) {
              return this.titles.join(separator); // A comment at the end.
            }
            """)
        }

        @JS(symbol: .iterator)
        func makeIterator() -> JavaScriptObject {
          #script("function* () { yield* this.titles; }")
        }

        @JS(symbol: .toStringTag)
        var tag: String {
          #script("function () { return 'Playlist'; }")
        }

        @JS
        var volume: Double {
          get { #script("function () { return this._volume ?? 1; }") }
          set { #script("function (value) { this._volume = value; }") }
        }

        @JS
        static func make() -> Playlist {
          #script("function () { return new this(); }")
        }
      }
      """#,
      expandedSource: #"""
        public final class Playlist: SharedObject {
          @JavaScriptActor
          var titles: [String] { [] }

          /// Joins the titles with the separator.
          @available(*, unavailable, message: "'format(separator:)' is implemented in JavaScript")
          func format(separator: String) -> String {
            fatalError("'format(separator:)' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'makeIterator()' is implemented in JavaScript")
          func makeIterator() -> JavaScriptObject {
            fatalError("'makeIterator()' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'tag' is implemented in JavaScript")
          var tag: String {
            fatalError("'tag' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'volume' is implemented in JavaScript")
          var volume: Double {
            get { fatalError("'volume' is implemented in JavaScript") }
            set { fatalError("'volume' is implemented in JavaScript") }
          }
          @available(*, unavailable, message: "'make()' is implemented in JavaScript")
          static func make() -> Playlist {
            fatalError("'make()' is implemented in JavaScript")
          }

          nonisolated public override class var _jsName: String {
            "Playlist"
          }

          nonisolated public override class var _jsClassType: (any AnyJavaScriptClass.Type)? {
            Playlist.self
          }

          nonisolated public override class var _jsSuperclassType: (any AnyJavaScriptClass.Type)? {
            super._jsClassType
          }

          @JavaScriptActor
          public override class func _decorateClass(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            try prototype.setProperty("format", value: runtime.eval(label: "Playlist.prototype.format", "(function (separator) {\n  return this.titles.join(separator); // A comment at the end.\n}\n)"))
            try prototype.setProperty(JavaScriptPropNameID(runtime, symbol: JavaScriptSymbol.wellKnown(runtime, .iterator)), value: runtime.eval(label: "Playlist.prototype[Symbol.iterator]", "(function* () { yield* this.titles; }\n)"))
            let titlesDescriptor = runtime.createObject()
            titlesDescriptor.setProperty("enumerable", value: true)
            titlesDescriptor.setProperty("get") { (this: borrowing JavaScriptBorrowedValue, arguments: consuming JavaScriptValuesBuffer, result: borrowing JavaScriptValue.Slot, runtime: borrowing JavaScriptRuntime) in
              let _self = try SharedObject.native(from: this.asObject(in: runtime), as: Playlist.self)
              try [String].encode(_self.titles, into: result, in: runtime)
            }
            prototype.defineProperty("titles", descriptor: titlesDescriptor)
            let tagDescriptor = runtime.createObject()
            tagDescriptor.setProperty("enumerable", value: true)
            try tagDescriptor.setProperty("get", value: runtime.eval(label: "get Playlist.prototype[Symbol.toStringTag]", "(function () { return 'Playlist'; }\n)"))
            try prototype.defineProperty(JavaScriptSymbol.wellKnown(runtime, .toStringTag), descriptor: tagDescriptor)
            let volumeDescriptor = runtime.createObject()
            volumeDescriptor.setProperty("enumerable", value: true)
            try volumeDescriptor.setProperty("get", value: runtime.eval(label: "get Playlist.prototype.volume", "(function () { return this._volume ?? 1; }\n)"))
            try volumeDescriptor.setProperty("set", value: runtime.eval(label: "set Playlist.prototype.volume", "(function (value) { this._volume = value; }\n)"))
            prototype.defineProperty("volume", descriptor: volumeDescriptor)
          }

          @JavaScriptActor
          public override class func _decorateClass(constructor: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            try constructor.setProperty("make", value: runtime.eval(label: "Playlist.make", "(function () { return new this(); }\n)"))
          }
        }
        """#
    )
  }

  @Test
  func `Module members written in JavaScript bind on the module object, with labels that name the module`() {
    assertExpansion(
      """
      @ExpoModule("MathTools")
      public final class MathModule {
        @JS
        func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
          #script("function (value, low, high) { return Math.min(Math.max(value, low), high); }")
        }

        @JS(symbol: "app.describe")
        var label: String {
          get {
            #script("function () { return 'MathTools'; }")
          }
        }
      }
      """,
      expandedSource: #"""
        public final class MathModule {
          @available(*, unavailable, message: "'clamp(_:_:_:)' is implemented in JavaScript")
          func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
            fatalError("'clamp(_:_:_:)' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'label' is implemented in JavaScript")
          var label: String {
            get {
              fatalError("'label' is implemented in JavaScript")
            }
          }

          nonisolated public static let _jsName = "MathTools"

          nonisolated(unsafe) public weak var appContext: AppContext?

          nonisolated public required init(appContext: AppContext) {
            self.appContext = appContext
          }

          @JavaScriptActor
          public func _decorateModule(object: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            try object.setProperty("clamp", value: runtime.eval(label: "MathTools.clamp", "(function (value, low, high) { return Math.min(Math.max(value, low), high); }\n)"))
            let labelDescriptor = runtime.createObject()
            labelDescriptor.setProperty("enumerable", value: true)
            try labelDescriptor.setProperty("get", value: runtime.eval(label: "get MathTools[app.describe]", "(function () { return 'MathTools'; }\n)"))
            try object.defineProperty(JavaScriptSymbol.for(runtime, "app.describe"), descriptor: labelDescriptor)
          }
        }

        extension MathModule: nonisolated AnyModule {
        }
        """#
    )
  }

  @Test
  func `JavaScript class members written in JavaScript bind next to a native constructor`() {
    assertExpansion(
      """
      @JSClass
      public final class Vector {
        @JS
        init() {}

        @JS("describe")
        func summary(prefix: String) -> String {
          #script("function (prefix) { return prefix + this.constructor.name; }")
        }

        @JS
        static var version: String {
          #script("function () { return '1.0'; }")
        }
      }
      """,
      expandedSource: #"""
        public final class Vector {
          @JavaScriptActor
          init() {}
          @available(*, unavailable, message: "'summary(prefix:)' is implemented in JavaScript")
          func summary(prefix: String) -> String {
            fatalError("'summary(prefix:)' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'version' is implemented in JavaScript")
          static var version: String {
            fatalError("'version' is implemented in JavaScript")
          }

          nonisolated public class var _jsName: String {
            "Vector"
          }

          nonisolated public class var _jsClassType: (any AnyJavaScriptClass.Type)? {
            Vector.self
          }

          nonisolated public class var _jsSuperclassType: (any AnyJavaScriptClass.Type)? {
            nil
          }

          @JavaScriptActor
          public class func _decorateClass(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            try prototype.setProperty("describe", value: runtime.eval(label: "Vector.prototype.describe", "(function (prefix) { return prefix + this.constructor.name; }\n)"))
          }

          @JavaScriptActor
          public class func _decorateClass(constructor: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            let versionDescriptor = runtime.createObject()
            versionDescriptor.setProperty("enumerable", value: true)
            try versionDescriptor.setProperty("get", value: runtime.eval(label: "get Vector.version", "(function () { return '1.0'; }\n)"))
            constructor.defineProperty("version", descriptor: versionDescriptor)
          }

          @JavaScriptActor
          public class func _constructInstance(this: borrowing JavaScriptValue, arguments: borrowing JavaScriptValuesBuffer, in runtime: JavaScriptRuntime) throws -> (any AnyJavaScriptClass)? {
            guard arguments.count == 0 else {
              throw Exceptions.ArgumentsRangeMismatch((functionName: "Vector", received: arguments.count, required: 0, maximum: 0))
            }
            return Vector()
          }
        }

        extension Vector: nonisolated AnyJavaScriptClass, nonisolated JavaScriptDecodable {
        }
        """#
    )
  }

  @Test
  func `The evaluated source keeps the value of a raw string, an escape and a multi-line string`() {
    assertExpansion(
      #"""
      @ExpoModule
      public final class Strings {
        @JS
        func quote(_ text: String) -> String {
          #script(#"function (text) { return "\"" + text + "\""; }"#)
        }

        @JS
        func letter() -> String {
          #script("function () { return '\u{41}\t'; }")
        }

        @JS
        func lines() -> [String] {
          #script("""
            function () {
              return [
                'a',
              ];
            }
            """)
        }
      }
      """#,
      expandedSource: #"""
        public final class Strings {
          @available(*, unavailable, message: "'quote(_:)' is implemented in JavaScript")
          func quote(_ text: String) -> String {
            fatalError("'quote(_:)' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'letter()' is implemented in JavaScript")
          func letter() -> String {
            fatalError("'letter()' is implemented in JavaScript")
          }
          @available(*, unavailable, message: "'lines()' is implemented in JavaScript")
          func lines() -> [String] {
            fatalError("'lines()' is implemented in JavaScript")
          }

          nonisolated public static let _jsName = "Strings"

          nonisolated(unsafe) public weak var appContext: AppContext?

          nonisolated public required init(appContext: AppContext) {
            self.appContext = appContext
          }

          @JavaScriptActor
          public func _decorateModule(object: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            try object.setProperty("quote", value: runtime.eval(label: "Strings.quote", "(function (text) { return \"\\\"\" + text + \"\\\"\"; }\n)"))
            try object.setProperty("letter", value: runtime.eval(label: "Strings.letter", "(function () { return 'A\t'; }\n)"))
            try object.setProperty("lines", value: runtime.eval(label: "Strings.lines", "(function () {\n  return [\n    'a',\n  ];\n}\n)"))
          }
        }

        extension Strings: nonisolated AnyModule {
        }
        """#
    )
  }

  @Test
  func `#script reports a source that isn't a string literal, and warns about an arrow function that reads this`() {
    assertExpansion(
      """
      @ExpoModule
      public final class Tools {
        @JS
        func describe() -> String {
          #script(source)
        }

        @JS
        func add() -> Int {
          #script("(a, b) => a + b")
        }

        @JS
        func name() -> String {
          #script("async () => this.name")
        }
      }
      """,
      expandedSource: """
        @ExpoModule
        public final class Tools {
          @JS
          func describe() -> String {
            fatalError("'describe()' is implemented in JavaScript")
          }

          @JS
          func add() -> Int {
            fatalError("'add()' is implemented in JavaScript")
          }

          @JS
          func name() -> String {
            fatalError("'name()' is implemented in JavaScript")
          }
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "#script takes the JavaScript source as one string literal without interpolation: the class macro copies the source into the hook that binds the members, which runs without an instance",
          line: 5,
          column: 5
        ),
        DiagnosticSpec(
          message:
            "This arrow function reads 'this', which an arrow function takes from where it's defined, not from the call. So 'this' isn't the object that JavaScript calls the member on. Write a 'function' expression instead, such as 'function () { ... }'",
          line: 15,
          column: 13,
          severity: .warning
        ),
      ],
      macroSpecs: scriptOnlySpecs
    )
  }

  @Test
  func `#script reports a use outside a binding class`() {
    assertExpansion(
      """
      @SharedObject
      public final class Shape: SharedObject {
        struct Nested {
          @JS
          func corners() -> Int {
            #script("function () { return 0; }")
          }
        }
      }

      extension Shape {
        @JS
        func sides() -> Int {
          #script("function () { return 0; }")
        }
      }

      struct Plain {
        @JS
        var area: Double {
          #script("function () { return 0; }")
        }
      }

      func area() -> Double {
        #script("function () { return 0; }")
      }
      """,
      expandedSource: """
        @SharedObject
        public final class Shape: SharedObject {
          struct Nested {
            @JS
            func corners() -> Int {
              fatalError("'corners()' is implemented in JavaScript")
            }
          }
        }

        extension Shape {
          @JS
          func sides() -> Int {
            fatalError("'sides()' is implemented in JavaScript")
          }
        }

        struct Plain {
          @JS
          var area: Double {
            fatalError("'area' is implemented in JavaScript")
          }
        }

        func area() -> Double {
          fatalError("'area()' is implemented in JavaScript")
        }
        """,
      diagnostics: [(6, 7), (14, 5), (21, 5), (26, 3)].map { position in
        DiagnosticSpec(message: outsideBindingClassMessage, line: position.0, column: position.1)
      },
      macroSpecs: scriptOnlySpecs
    )
  }

  @Test
  func `#script doesn't report a use whose lexical context leaves out the member or the class`() throws {
    // The compiler of Xcode 26.4 passes a different lexical context for a getter or setter than Swift 6.4,
    // which passes the property. `#script` reports nothing that it can't see in every context, and the
    // class macros report the misuses in a binding class.
    let source = """
      @SharedObject
      public final class Shape: SharedObject {
        @JS
        var tag: String {
          get { #script("function () { return 'Shape'; }") }
        }
      }
      """
    let tree = Parser.parse(source: source)
    let classDecl = try #require(tree.statements.first?.item.as(ClassDeclSyntax.self))
    let binding = try #require(classDecl.memberBlock.members.first?.decl.as(VariableDeclSyntax.self)?.bindings.first)
    guard case .accessors(let accessors) = binding.accessorBlock?.accessors, let getter = accessors.first,
      let item = getter.body?.statements.first,
      let script = Syntax(item.item).asProtocol(FreestandingMacroExpansionSyntax.self),
      let getterContext = getter.asMacroLexicalContext(),
      let classContext = classDecl.asMacroLexicalContext()
    else {
      Issue.record("The getter isn't in the parsed source")
      return
    }
    let lexicalContexts: [[Syntax]] = [[], [getterContext], [getterContext, classContext], [classContext]]
    for lexicalContext in lexicalContexts {
      let context = BasicMacroExpansionContext(lexicalContext: lexicalContext)
      let expansion = try ScriptMacro.expansion(of: script, in: context)
      #expect(context.diagnostics.isEmpty)
      #expect(expansion.description == #"fatalError("This member is implemented in JavaScript")"#)
    }
  }

  @Test
  func `Class macros report #script in an initializer, a property observer, a member without @JS and a closure`() {
    assertExpansion(
      """
      @JSClass
      public final class Shape {
        @JS
        init() {
          #script("function () {}")
        }

        @JS
        var sides: Int = 0 {
          didSet {
            #script("function () {}")
          }
        }

        func area() -> Double {
          #script("function () { return 0; }")
        }

        @JS
        func corners() -> [Int] {
          [1].map { _ in #script("function () {}") }
        }
      }
      """,
      expandedSource: """
        public final class Shape {
          @JavaScriptActor
          init() {
            fatalError("This member is implemented in JavaScript")
          }
          @JavaScriptActor
          var sides: Int = 0 {
            didSet {
              fatalError("'sides' is implemented in JavaScript")
            }
          }

          func area() -> Double {
            fatalError("'area()' is implemented in JavaScript")
          }
          @JavaScriptActor
          func corners() -> [Int] {
            [1].map { _ in fatalError("'corners()' is implemented in JavaScript") }
          }

          nonisolated public class var _jsName: String {
            "Shape"
          }

          nonisolated public class var _jsClassType: (any AnyJavaScriptClass.Type)? {
            Shape.self
          }

          nonisolated public class var _jsSuperclassType: (any AnyJavaScriptClass.Type)? {
            nil
          }

          @JavaScriptActor
          public class func _decorateClass(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
          }

          @JavaScriptActor
          public class func _decorateClass(constructor: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
          }

          @JavaScriptActor
          public class func _constructInstance(this: borrowing JavaScriptValue, arguments: borrowing JavaScriptValuesBuffer, in runtime: JavaScriptRuntime) throws -> (any AnyJavaScriptClass)? {
            guard arguments.count == 0 else {
              throw Exceptions.ArgumentsRangeMismatch((functionName: "Shape", received: arguments.count, required: 0, maximum: 0))
            }
            return Shape()
          }
        }

        extension Shape: nonisolated AnyJavaScriptClass, nonisolated JavaScriptDecodable {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "#script can't be the body of an initializer: JavaScript constructs an instance with the native initializer. Write a static @JS function in JavaScript instead",
          line: 5,
          column: 5
        ),
        DiagnosticSpec(
          message:
            "#script can't be in a property observer: a property with observers is stored. Make the property computed, with #script in its getter",
          line: 11,
          column: 7
        ),
        DiagnosticSpec(
          message:
            "#script works only in a @JS member: the class macro binds only the @JS members, so JavaScript wouldn't get this one. Add @JS to the member",
          line: 16,
          column: 5
        ),
        DiagnosticSpec(
          message:
            "#script can't be used in a closure. It must be the only statement of the body of a @JS function, or of the getter or setter of a @JS property",
          line: 21,
          column: 20
        ),
      ]
    )
  }

  @Test
  func
    `Class macros report #script next to other statements, as an initial value, next to a Swift accessor and with other bindings`()
  {
    assertExpansion(
      """
      @SharedObject
      public final class Cache: SharedObject {
        @JS
        func size() -> Int {
          print("size")
          #script("function () { return 0; }")
        }

        @JS
        let name: String = #script("function () {}")

        @JS
        var limit: Int {
          get { #script("function () { return 1; }") }
          set { print(newValue) }
        }

        @JS
        var first: Int { #script("function () { return 1; }") }, second: Int { 2 }
      }
      """,
      expandedSource: """
        public final class Cache: SharedObject {
          @JavaScriptActor
          func size() -> Int {
            print("size")
            fatalError("'size()' is implemented in JavaScript")
          }
          @JavaScriptActor
          let name: String = fatalError("'name' is implemented in JavaScript")
          @JavaScriptActor
          var limit: Int {
            get { fatalError("'limit' is implemented in JavaScript") }
            set { print(newValue) }
          }
          @JavaScriptActor
          var first: Int { fatalError("'first' is implemented in JavaScript") }, second: Int { 2 }

          nonisolated public override class var _jsName: String {
            "Cache"
          }

          nonisolated public override class var _jsClassType: (any AnyJavaScriptClass.Type)? {
            Cache.self
          }

          nonisolated public override class var _jsSuperclassType: (any AnyJavaScriptClass.Type)? {
            super._jsClassType
          }

          @JavaScriptActor
          public override class func _decorateClass(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
            let secondDescriptor = runtime.createObject()
            secondDescriptor.setProperty("enumerable", value: true)
            secondDescriptor.setProperty("get") { (this: borrowing JavaScriptBorrowedValue, arguments: consuming JavaScriptValuesBuffer, result: borrowing JavaScriptValue.Slot, runtime: borrowing JavaScriptRuntime) in
              let _self = try SharedObject.native(from: this.asObject(in: runtime), as: Cache.self)
              try Int.encode(_self.second, into: result, in: runtime)
            }
            prototype.defineProperty("second", descriptor: secondDescriptor)
          }

          @JavaScriptActor
          public override class func _decorateClass(constructor: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
          }
        }
        """,
      diagnostics: [
        // swift-syntax reports a peer macro on a declaration with more than one binding first.
        DiagnosticSpec(message: "peer macro can only be applied to a single variable", line: 18, column: 3),
        DiagnosticSpec(message: placementMessage, line: 6, column: 5),
        DiagnosticSpec(
          message:
            "#script can't be the initial value of a stored property: Swift runs the initial value for each instance, and a stored property can't be unavailable in Swift. Make the property computed, such as 'var name: String { #script(\"function () { ... }\") }'",
          line: 10,
          column: 22
        ),
        DiagnosticSpec(
          message:
            "A @JS property written in JavaScript needs #script in both its getter and its setter: JavaScript calls the scripts, so it can't call a Swift accessor of the same property",
          line: 15,
          column: 5
        ),
        DiagnosticSpec(
          message: "Declare a @JS property written in JavaScript on its own, with one name in the declaration",
          line: 19,
          column: 20
        ),
      ]
    )
  }

  @Test
  func `@JS reports the options and the runtime parameter that don't apply to a member written in JavaScript`() {
    assertExpansion(
      """
      @JS(.concurrent)
      func load() async -> String {
        #script("async function () { return ''; }")
      }

      @JS(.withAsync("fetchAsync"))
      func fetch(in runtime: borrowing JavaScriptRuntime) -> String {
        #script("function () { return ''; }")
      }

      @JS(.cached)
      var version: String {
        #script("function () { return '1.0'; }")
      }
      """,
      expandedSource: """
        func load() async -> String {
          #script("async function () { return ''; }")
        }
        func fetch(in runtime: borrowing JavaScriptRuntime) -> String {
          #script("function () { return ''; }")
        }
        var version: String {
          #script("function () { return '1.0'; }")
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'.concurrent' doesn't apply to a @JS member written in JavaScript: the script runs on the JavaScript thread. Remove '.concurrent'",
          line: 1,
          column: 1
        ),
        DiagnosticSpec(
          message:
            "'.withAsync' doesn't apply to a @JS function written in JavaScript: the script can return a promise itself, for example as an 'async function'. Remove '.withAsync'",
          line: 6,
          column: 5
        ),
        DiagnosticSpec(
          message:
            "A @JS function written in JavaScript can't take the JavaScript runtime: JavaScript calls the script directly, so no binding passes the runtime. Remove the parameter",
          line: 7,
          column: 12
        ),
        DiagnosticSpec(
          message:
            "'.cached' applies only to a getter written in Swift, not to one written in JavaScript. Remove '.cached'",
          line: 11,
          column: 1
        ),
      ],
      macroSpecs: jsOnlySpecs
    )
  }
}
