import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// `#script("...")`, the body of a `@JS` function, or of the getter or setter of a `@JS` property, that is
/// written in JavaScript:
///
///   @JS
///   func format(separator: String) -> String {
///     #script("function (separator) { return this.titles.join(separator); }")
///   }
///
///   @JS(symbol: .toStringTag)
///   var tag: String {
///     #script("function () { return this.constructor.name; }")
///   }
///
/// The macro returns `Never` and expands to `fatalError(...)`, so the body type-checks for any return
/// type. It doesn't bind anything itself: `@ExpoModule`, `@SharedObject` and `@JSClass` read the script
/// from the member, evaluate it in their decorate hook and bind the resulting function, and mark the
/// member unavailable in Swift (see `ScriptMembers.swift`). So nothing reaches the `fatalError`.
///
/// The macro reports what its lexical context shows: a script that isn't one string literal, a use
/// outside the body of a function or of a getter or setter, in a member without `@JS`, and outside a
/// binding class. It warns about an arrow function that reads `this`, since an arrow function takes
/// `this` from where it's defined, not from the call.
public struct ScriptMacro: ExpressionMacro {
  public static func expansion(
    of node: some FreestandingMacroExpansionSyntax,
    in context: some MacroExpansionContext
  ) throws -> ExprSyntax {
    let member = diagnoseLexicalContext(of: node, in: context)
    if let source = scriptSource(of: node) {
      if isArrowFunctionReadingThis(source) {
        context.diagnose(Diagnostic(node: node.arguments, message: ScriptMessage.arrowFunction))
      }
    } else {
      context.diagnose(Diagnostic(node: node, message: ScriptMessage.literal))
    }
    let message = scriptMemberUnavailableMessage(for: member.flatMap { scriptMemberDisplayName(of: $0) })
    return "fatalError(\(raw: swiftStringLiteral(message)))"
  }
}

/// Reports a use of `#script` in a place that its lexical context shows to be wrong, and returns the
/// member that it's in, which names the member in the `fatalError`. The lexical context leaves out the
/// bodies, accessors and initial values, so the class macro reports what only those show, such as a
/// `#script` next to other statements (see `diagnoseScriptMembers`). So `try`, `await` and `unsafe` are
/// skipped here: the class macro reports them, since `#script` isn't the only statement then.
private func diagnoseLexicalContext(
  of node: some FreestandingMacroExpansionSyntax,
  in context: some MacroExpansionContext
) -> Syntax? {
  var contexts = context.lexicalContext.drop(while: {
    $0.is(TryExprSyntax.self) || $0.is(AwaitExprSyntax.self) || $0.is(UnsafeExprSyntax.self)
  })
  guard let first = contexts.first else {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.placement))
    return nil
  }
  if first.is(ClosureExprSyntax.self) {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.closure))
    return nil
  }
  let accessor = first.as(AccessorDeclSyntax.self)
  if accessor != nil {
    contexts = contexts.dropFirst()
  }
  guard let member = contexts.first, let memberDecl = member.as(DeclSyntax.self) else {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.placement))
    return nil
  }
  if member.is(InitializerDeclSyntax.self) {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.initializer))
    return nil
  }
  guard member.is(FunctionDeclSyntax.self) || member.is(VariableDeclSyntax.self) else {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.placement))
    return nil
  }
  if let accessor {
    switch accessor.accessorSpecifier.tokenKind {
    case .keyword(.get), .keyword(.set):
      break
    case .keyword(.willSet), .keyword(.didSet):
      context.diagnose(Diagnostic(node: node, message: ScriptMessage.observer))
      return member
    default:
      context.diagnose(Diagnostic(node: node, message: ScriptMessage.placement))
      return member
    }
  }
  guard isBindingClass(contexts.dropFirst().first) else {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.outsideBindingClass))
    return member
  }
  guard memberHasJSAttribute(memberDecl) else {
    context.diagnose(Diagnostic(node: node, message: ScriptMessage.missingJS))
    return member
  }
  return member
}

/// True when the JavaScript source is an arrow function, such as `() => this.name` or
/// `async (value) => { ... }`, that mentions `this`. An arrow function takes `this` from where it's
/// defined, so it doesn't get the object that JavaScript calls the member on. An arrow function that
/// doesn't read `this` works, so it gets no warning.
private func isArrowFunctionReadingThis(_ source: String) -> Bool {
  var scanner = JavaScriptScanner(source)
  scanner.skipTrivia()
  if scanner.consumeWord("async") {
    scanner.skipTrivia()
  }
  if scanner.peek == "(" {
    guard scanner.skipBalancedParentheses() else {
      return false
    }
  } else if !scanner.consumeIdentifier() {
    return false
  }
  scanner.skipTrivia()
  return scanner.consume("=>") && mentionsThis(source)
}

/// True when `this` appears in the source as a word.
private func mentionsThis(_ source: String) -> Bool {
  let scalars = Array(source.unicodeScalars)
  let word = Array("this".unicodeScalars)
  guard scalars.count >= word.count else {
    return false
  }
  for start in 0...(scalars.count - word.count) where Array(scalars[start..<(start + word.count)]) == word {
    let before = start > 0 ? scalars[start - 1] : nil
    let after = start + word.count < scalars.count ? scalars[start + word.count] : nil
    if !(before.map(isIdentifierPart) ?? false) && !(after.map(isIdentifierPart) ?? false) {
      return true
    }
  }
  return false
}

private func isIdentifierPart(_ scalar: Unicode.Scalar) -> Bool {
  return scalar == "_" || scalar == "$" || scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
}

/// Reads the start of a JavaScript source, enough to tell an arrow function from a function expression.
private struct JavaScriptScanner {
  private let scalars: [Unicode.Scalar]
  private var index = 0

  init(_ source: String) {
    scalars = Array(source.unicodeScalars)
  }

  var peek: Unicode.Scalar? {
    index < scalars.count ? scalars[index] : nil
  }

  private func scalar(at offset: Int) -> Unicode.Scalar? {
    index + offset < scalars.count ? scalars[index + offset] : nil
  }

  /// Skips white space, line comments and block comments.
  mutating func skipTrivia() {
    while let scalar = peek {
      if scalar.properties.isWhitespace {
        index += 1
      } else if scalar == "/", self.scalar(at: 1) == "/" {
        while let next = peek, next != "\n" {
          index += 1
        }
      } else if scalar == "/", self.scalar(at: 1) == "*" {
        index += 2
        while peek != nil, !(peek == "*" && self.scalar(at: 1) == "/") {
          index += 1
        }
        index = min(index + 2, scalars.count)
      } else {
        return
      }
    }
  }

  /// Consumes `text` when the source continues with it.
  mutating func consume(_ text: String) -> Bool {
    let expected = Array(text.unicodeScalars)
    guard index + expected.count <= scalars.count,
      Array(scalars[index..<(index + expected.count)]) == expected
    else {
      return false
    }
    index += expected.count
    return true
  }

  /// Consumes `word` when the source continues with it and no identifier character follows.
  mutating func consumeWord(_ word: String) -> Bool {
    let start = index
    guard consume(word), !(peek.map(isIdentifierPart) ?? false) else {
      index = start
      return false
    }
    return true
  }

  /// Consumes an identifier, such as the only parameter of `value => value * 2`.
  mutating func consumeIdentifier() -> Bool {
    guard let first = peek, isIdentifierPart(first), !("0"..."9").contains(first) else {
      return false
    }
    while let scalar = peek, isIdentifierPart(scalar) {
      index += 1
    }
    return true
  }

  /// Consumes a group in parentheses, with the groups nested in it. Returns false when the source ends
  /// before the group closes.
  mutating func skipBalancedParentheses() -> Bool {
    var depth = 0
    while let scalar = peek {
      index += 1
      if scalar == "(" {
        depth += 1
      } else if scalar == ")" {
        depth -= 1
        if depth == 0 {
          return true
        }
      }
    }
    return false
  }
}

private enum ScriptMessage: String, ExpoDiagnosticMessage {
  case literal
  case placement
  case closure
  case initializer
  case observer
  case missingJS
  case outsideBindingClass
  case arrowFunction

  var message: String {
    switch self {
    case .literal:
      return
        "#script takes the JavaScript source as one string literal without interpolation: the class macro copies the source into the hook that binds the members, which runs without an instance"
    case .placement:
      return
        "#script must be the only statement of the body of a @JS function, or of the getter or setter of a @JS property"
    case .closure:
      return
        "#script can't be used in a closure. It must be the only statement of the body of a @JS function, or of the getter or setter of a @JS property"
    case .initializer:
      return
        "#script can't be the body of an initializer: JavaScript constructs an instance with the native initializer. Write a static @JS function in JavaScript instead"
    case .observer:
      return
        "#script can't be in a property observer: a property with observers is stored. Make the property computed, with #script in its getter"
    case .missingJS:
      return
        "#script works only in a @JS member: the class macro binds only the @JS members, so JavaScript wouldn't get this one. Add @JS to the member"
    case .outsideBindingClass:
      return
        "#script works only in a @JS member of an @ExpoModule, @SharedObject or @JSClass class, whose macro binds the script to JavaScript"
    case .arrowFunction:
      return
        "This arrow function reads 'this', which an arrow function takes from where it's defined, not from the call. So 'this' isn't the object that JavaScript calls the member on. Write a 'function' expression instead, such as 'function () { ... }'"
    }
  }

  var id: String {
    switch self {
    case .literal:
      return "script-literal"
    case .placement:
      return "script-placement"
    case .closure:
      return "script-in-closure"
    case .initializer:
      return "script-in-initializer"
    case .observer:
      return "script-in-observer"
    case .missingJS:
      return "script-without-js"
    case .outsideBindingClass:
      return "script-outside-binding-class"
    case .arrowFunction:
      return "script-arrow-function"
    }
  }

  var severity: DiagnosticSeverity {
    return self == .arrowFunction ? .warning : .error
  }
}
