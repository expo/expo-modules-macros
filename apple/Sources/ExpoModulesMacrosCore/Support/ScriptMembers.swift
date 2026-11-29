import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

// A `@JS` member written in JavaScript is a function whose body is only `#script("...")`, or a computed
// property whose getter, and setter when it has one, are only `#script("...")`. `#script` expands to
// `fatalError(...)`, so the Swift body type-checks for any type (see `ScriptMacro`). The class macro
// evaluates each script in its decorate hook and binds the resulting JavaScript function instead of a
// native one, and its member attribute role marks the member unavailable in Swift.
//
// `ScriptMacro` reports what its lexical context shows: a use outside a function, getter or setter, in
// a member without `@JS` and outside a binding class. The lexical context leaves out bodies, accessors
// and initializers, so the class macro reports the rest (see `diagnoseScriptMembers`).

/// The name of the macro, as `#script` is written.
internal let scriptMacroName = "script"

/// The use of `#script` that `item` is, or `nil` for any other statement. A freestanding macro in a
/// statement position can be parsed as a declaration or as an expression.
private func scriptCall(in item: CodeBlockItemSyntax) -> (any FreestandingMacroExpansionSyntax)? {
  var node = Syntax(item.item)
  if let statement = node.as(ExpressionStmtSyntax.self) {
    node = Syntax(statement.expression)
  }
  guard let call = node.asProtocol(FreestandingMacroExpansionSyntax.self),
    call.macroName.text == scriptMacroName
  else {
    return nil
  }
  return call
}

/// The `#script(...)` that is the only statement of `statements`, or `nil`.
internal func soleScriptCall(in statements: CodeBlockItemListSyntax?) -> (any FreestandingMacroExpansionSyntax)? {
  guard let statements, statements.count == 1, let item = statements.first else {
    return nil
  }
  return scriptCall(in: item)
}

/// The JavaScript source of a `#script(...)`: the value of its string literal, or `nil` when the
/// argument isn't one string literal without interpolation, which `ScriptMacro` reports.
internal func scriptSource(of call: some FreestandingMacroExpansionSyntax) -> String? {
  guard call.trailingClosure == nil, call.additionalTrailingClosures.isEmpty,
    call.arguments.count == 1, let argument = call.arguments.first, argument.label == nil,
    let literal = argument.expression.as(StringLiteralExprSyntax.self)
  else {
    return nil
  }
  return literal.representedLiteralValue
}

/// The source that the decorate hook evaluates for a `#script(...)`, as the content of a plain Swift
/// string literal, or `nil` when the argument isn't a string literal (see `scriptSource(of:)`). The
/// script is put in parentheses, so that `eval` reads a function expression and not a declaration.
/// The closing parenthesis goes on a new line, so that a line comment at the end of the script doesn't
/// hide it.
internal func evaluatedScriptLiteralContent(of call: some FreestandingMacroExpansionSyntax) -> String? {
  return scriptSource(of: call).map { swiftStringLiteralContent("(\($0)\n)") }
}

/// The `#script(...)` of a function written in JavaScript, or `nil` when the body isn't only `#script`.
internal func functionScriptCall(_ funcDecl: FunctionDeclSyntax) -> (any FreestandingMacroExpansionSyntax)? {
  return soleScriptCall(in: funcDecl.body?.statements)
}

/// The `#script(...)` of the getter and the setter of a property binding written in JavaScript, or
/// `nil` when it isn't one: a getter-only computed property whose getter is only `#script`, or a
/// computed property with only a `get` and a `set` accessor, each only `#script`.
internal func propertyScriptCalls(
  _ binding: PatternBindingSyntax
) -> (getter: any FreestandingMacroExpansionSyntax, setter: (any FreestandingMacroExpansionSyntax)?)? {
  guard binding.initializer == nil, let accessorBlock = binding.accessorBlock else {
    return nil
  }
  switch accessorBlock.accessors {
  case .getter(let statements):
    return soleScriptCall(in: statements).map { ($0, nil) }
  case .accessors(let accessors):
    var getter: (any FreestandingMacroExpansionSyntax)?
    var setter: (any FreestandingMacroExpansionSyntax)?
    for accessor in accessors {
      guard let call = soleScriptCall(in: accessor.body?.statements) else {
        return nil
      }
      switch accessor.accessorSpecifier.tokenKind {
      case .keyword(.get):
        getter = call
      case .keyword(.set):
        setter = call
      default:
        return nil
      }
    }
    return getter.map { ($0, setter) }
  }
}

/// True for a member written in JavaScript: a function whose body is only `#script`, or a property
/// with one binding whose accessors are only `#script` (see `propertyScriptCalls`). The class macro
/// binds the script, and its member attribute role marks the member unavailable in Swift.
internal func isScriptMember(_ decl: some SyntaxProtocol) -> Bool {
  if let funcDecl = decl.as(FunctionDeclSyntax.self) {
    return functionScriptCall(funcDecl) != nil
  }
  if let varDecl = decl.as(VariableDeclSyntax.self), varDecl.bindings.count == 1,
    let binding = varDecl.bindings.first
  {
    return varDecl.bindingSpecifier.tokenKind == .keyword(.var) && propertyScriptCalls(binding) != nil
  }
  return false
}

/// How messages name a member written in JavaScript: a function with its argument labels, such as
/// `format(separator:)`, or the name of a property.
internal func scriptMemberDisplayName(of decl: some SyntaxProtocol) -> String? {
  if let funcDecl = decl.as(FunctionDeclSyntax.self) {
    let labels = funcDecl.signature.parameterClause.parameters.map { "\(withoutBackticks($0.firstName.text)):" }
    return "\(withoutBackticks(funcDecl.name.text))(\(labels.joined()))"
  }
  if let identifier = decl.as(VariableDeclSyntax.self)?.bindings.first?.pattern.as(IdentifierPatternSyntax.self) {
    return withoutBackticks(identifier.identifier.text)
  }
  return nil
}

/// The message of the `fatalError` that `#script` expands to, and of the attribute that makes the
/// member unavailable in Swift.
internal func scriptMemberUnavailableMessage(for name: String?) -> String {
  return name.map { "'\($0)' is implemented in JavaScript" } ?? "This member is implemented in JavaScript"
}

/// The attribute that the member attribute role of a class macro adds to a member written in
/// JavaScript, so that a use in Swift is a compile error and never reaches the `fatalError` of
/// `#script`.
internal func scriptMemberUnavailableAttribute(for member: some SyntaxProtocol) -> AttributeSyntax {
  let message = swiftStringLiteral(scriptMemberUnavailableMessage(for: scriptMemberDisplayName(of: member)))
  return "@available(*, unavailable, message: \(raw: message))"
}

/// The uses of `#script` in `node`, outside the closures in it: `ScriptMacro` reports a use in a
/// closure.
private func scriptCalls(in node: some SyntaxProtocol) -> [Syntax] {
  let finder = ScriptCallFinder(viewMode: .sourceAccurate)
  finder.walk(node)
  return finder.calls
}

/// Collects the uses of `#script`, as an expression or in a statement position, outside closures.
private final class ScriptCallFinder: SyntaxVisitor {
  private(set) var calls: [Syntax] = []

  override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
    if node.macroName.text == scriptMacroName {
      calls.append(Syntax(node))
    }
    return .visitChildren
  }

  override func visit(_ node: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind {
    if node.macroName.text == scriptMacroName {
      calls.append(Syntax(node))
    }
    return .visitChildren
  }

  override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
    return .skipChildren
  }
}

/// True when `node` uses `#script` anywhere outside a closure. The class macro leaves such a member out
/// of the binding when it isn't a member written in JavaScript, since its body or getter traps.
internal func containsScriptCall(_ node: some SyntaxProtocol) -> Bool {
  return !scriptCalls(in: node).isEmpty
}

/// True when the class macro leaves a `@JS` function out of the binding because of `#script`: the
/// function uses `#script` but isn't written in JavaScript, or its script isn't a string literal. The
/// class macro or `#script` reports both.
internal func isLeftOutForScript(_ funcDecl: FunctionDeclSyntax) -> Bool {
  if let call = functionScriptCall(funcDecl) {
    return scriptSource(of: call) == nil
  }
  return funcDecl.body.map { containsScriptCall($0) } ?? false
}

/// Reports the uses of `#script` in the `@JS` members of a class body that the lexical context of
/// `ScriptMacro` doesn't show:
/// - `#script` next to other statements, or inside another expression or statement;
/// - `#script` in the initial value of a stored property;
/// - a property with one accessor written in JavaScript and one in Swift;
/// - `#script` in a declaration with more than one binding.
internal func diagnoseScriptMembers(in memberBlock: MemberBlockSyntax, in context: some MacroExpansionContext) {
  for member in flattenedMembers(memberBlock.members) {
    let decl = member.decl
    guard memberHasJSAttribute(decl) else {
      continue
    }
    if let funcDecl = decl.as(FunctionDeclSyntax.self), let body = funcDecl.body,
      functionScriptCall(funcDecl) == nil
    {
      for call in scriptCalls(in: body) {
        context.diagnose(Diagnostic(node: call, message: ScriptMemberMessage.notOnlyStatement))
      }
      continue
    }
    guard let varDecl = decl.as(VariableDeclSyntax.self) else {
      continue
    }
    if varDecl.bindings.count > 1 {
      for call in scriptCalls(in: varDecl.bindings) {
        context.diagnose(Diagnostic(node: call, message: ScriptMemberMessage.multipleBindings))
      }
      continue
    }
    guard let binding = varDecl.bindings.first else {
      continue
    }
    if let initializer = binding.initializer {
      for call in scriptCalls(in: initializer) {
        context.diagnose(Diagnostic(node: call, message: ScriptMemberMessage.storedProperty))
      }
    }
    guard let accessorBlock = binding.accessorBlock else {
      continue
    }
    switch accessorBlock.accessors {
    case .getter(let statements):
      if soleScriptCall(in: statements) == nil {
        for call in scriptCalls(in: statements) {
          context.diagnose(Diagnostic(node: call, message: ScriptMemberMessage.notOnlyStatement))
        }
      }
    case .accessors(let accessors):
      diagnoseScriptAccessors(accessors, in: context)
    }
  }
}

/// Reports a `get` or `set` accessor that uses `#script` next to other statements, and a property whose
/// `get` and `set` aren't both written in JavaScript. `ScriptMacro` reports `#script` in the other
/// accessors, such as `willSet`.
private func diagnoseScriptAccessors(_ accessors: AccessorDeclListSyntax, in context: some MacroExpansionContext) {
  var scriptAccessors: [AccessorDeclSyntax] = []
  var nativeAccessors: [AccessorDeclSyntax] = []
  for accessor in accessors {
    let kind = accessor.accessorSpecifier.tokenKind
    guard kind == .keyword(.get) || kind == .keyword(.set) else {
      continue
    }
    if soleScriptCall(in: accessor.body?.statements) != nil {
      scriptAccessors.append(accessor)
      continue
    }
    let calls = accessor.body.map { scriptCalls(in: $0) } ?? []
    for call in calls {
      context.diagnose(Diagnostic(node: call, message: ScriptMemberMessage.notOnlyStatement))
    }
    if calls.isEmpty {
      nativeAccessors.append(accessor)
    }
  }
  guard !scriptAccessors.isEmpty else {
    return
  }
  for accessor in nativeAccessors {
    context.diagnose(Diagnostic(node: accessor.accessorSpecifier, message: ScriptMemberMessage.mixedAccessors))
  }
}

private enum ScriptMemberMessage: String, ExpoDiagnosticMessage {
  case notOnlyStatement
  case storedProperty
  case mixedAccessors
  case multipleBindings

  var message: String {
    switch self {
    case .notOnlyStatement:
      return
        "#script must be the only statement of the body of a @JS function, or of the getter or setter of a @JS property. The script replaces the whole member in JavaScript, so the member can't run Swift code too"
    case .storedProperty:
      return
        "#script can't be the initial value of a stored property: Swift runs the initial value for each instance, and a stored property can't be unavailable in Swift. Make the property computed, such as 'var name: String { #script(\"function () { ... }\") }'"
    case .mixedAccessors:
      return
        "A @JS property written in JavaScript needs #script in both its getter and its setter: JavaScript calls the scripts, so it can't call a Swift accessor of the same property"
    case .multipleBindings:
      return "Declare a @JS property written in JavaScript on its own, with one name in the declaration"
    }
  }

  var id: String {
    switch self {
    case .notOnlyStatement:
      return "script-not-only-statement"
    case .storedProperty:
      return "script-stored-property"
    case .mixedAccessors:
      return "script-mixed-accessors"
    case .multipleBindings:
      return "script-multiple-bindings"
    }
  }

  var severity: DiagnosticSeverity {
    return .error
  }
}
