import SwiftSyntax
import SwiftSyntaxMacros

/// The members that `@ExpoView` adds to a UIKit view for its `@JS` functions and synchronous properties, or none
/// when the view has no `@JS` member that can be bound:
///
///   public nonisolated static var _hasJSMembers: Bool { true }
///
///   @JavaScriptActor
///   public static func _decorateView(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
///     prototype.setProperty("play") { … }
///   }
///
/// Core calls `_decorateView(prototype:in:)` once per runtime, when JavaScript first reads the view from
/// its module, and the React component of the view adds the object to the prototype chain of each host
/// instance. So `ref.current.play()` calls the function on the view of that instance.
///
/// Each function binds as an async function, which returns a promise: the arguments decode on the JavaScript
/// thread, the function runs on the main actor, where the view is, and the result encodes on the JavaScript
/// thread (see `Receiver.view`). So the arguments and the result must be `Sendable`, which
/// `_assertTypesConformance()` asserts next to the conversions, to report a type on the view.
///
/// A `nonisolated` property binds as an accessor that JavaScript reads and writes synchronously, on the JavaScript
/// thread (see `JSProperty.viewDecorateStatements(object:typeName:)`). The compiler allows it to use only state that
/// is safe to read off the main actor, such as a `Mutex` or an `Atomic` that the view updates on the main thread.
///
/// Only instance functions and `nonisolated` instance properties bind. `@JS` reports the other members that it
/// can't bind on a view (a property that isn't `nonisolated`, a `lazy` or `.cached` property, an initializer, a
/// static member, `.concurrent`, `.withAsync`, another global actor than `@MainActor`, the runtime parameter, a
/// closure that isn't `@Sendable` and JavaScript values), and they're left out here, so the build reports only those
/// errors. A view binds no member written in JavaScript: this reports each use of `#script` (see
/// `diagnoseScriptCallsInView`) and leaves out its member.
internal func viewMembers(
  of classDecl: ClassDeclSyntax,
  in context: some MacroExpansionContext
) -> [DeclSyntax] {
  let typeName = classDecl.name.text
  let aliases = TupleTypeAliases(in: classDecl.memberBlock)
  var functions: [JSFunction] = []
  var properties: [JSProperty] = []
  var assertions: [MemberConformanceAssertion] = []

  for member in classDecl.memberBlock.members {
    let originalDecl = member.decl
    if let originalVarDecl = originalDecl.as(VariableDeclSyntax.self),
      let originalAttribute = originalVarDecl.attributes.firstAttribute(named: "JS"),
      let varDecl = aliases.resolving(originalDecl).as(VariableDeclSyntax.self),
      let attribute = varDecl.attributes.firstAttribute(named: "JS"),
      isBindableViewProperty(varDecl, attribute: originalAttribute)
    {
      properties.append(
        contentsOf: collectProperties(varDecl: varDecl, attribute: attribute, originalVarDecl: originalVarDecl)
      )
      assertions.append(contentsOf: jsConformanceAssertionBodies(for: varDecl))
      continue
    }
    guard let originalFuncDecl = originalDecl.as(FunctionDeclSyntax.self),
      let originalAttribute = originalFuncDecl.attributes.firstAttribute(named: "JS"),
      let funcDecl = aliases.resolving(originalDecl).as(FunctionDeclSyntax.self),
      let attribute = funcDecl.attributes.firstAttribute(named: "JS"),
      isBindableViewFunction(funcDecl, attribute: originalAttribute),
      !containsScriptCall(originalFuncDecl)
    else {
      continue
    }
    functions.append(
      JSFunction(
        funcDecl: funcDecl,
        attribute: attribute,
        originalFuncDecl: originalFuncDecl,
        originalAttribute: originalAttribute
      ).viewFunction
    )
    assertions.append(contentsOf: viewFunctionConformanceAssertionBodies(for: funcDecl))
  }

  diagnoseJSInIfConfig(in: classDecl.memberBlock, in: context)
  diagnoseScriptCallsInView(in: classDecl.memberBlock, in: context)
  diagnoseJSNameCollisions(functions: functions, properties: properties, in: context)
  diagnoseReservedJSNames(functions: functions, properties: properties, on: .view, in: context)

  guard !functions.isEmpty || !properties.isEmpty else {
    return []
  }
  let object = Phase.prototype.rawValue
  let bindings =
    functions.map {
      $0.decorateStatements(object: object, receiver: .view(typeName: typeName), owner: "\(typeName).prototype")
    }
    + properties.map { $0.viewDecorateStatements(object: object, typeName: typeName) }
  var members: [DeclSyntax] = [
    "public nonisolated static var _hasJSMembers: Bool { true }",
    """
    @JavaScriptActor
    public static func _decorateView(prototype: borrowing JavaScriptObject, in runtime: JavaScriptRuntime) throws {
    \(raw: bindings.joined(separator: "\n"))
    }
    """,
  ]
  if let assertion = classConformanceAssertions(
    assertions,
    shadowingNames: declaredValueAndFunctionMemberNames(in: classDecl)
  ) {
    members.append(assertion)
  }
  return members
}

/// Whether `@ExpoView` binds the `@JS` function to JavaScript: an instance function with a signature that `@JS`
/// accepts, without an option that runs it off the main actor and without the runtime parameter. `@JS` reports
/// each of the others.
private func isBindableViewFunction(_ funcDecl: FunctionDeclSyntax, attribute: AttributeSyntax) -> Bool {
  return !hasUnsupportedJSSignature(funcDecl)
    && !isTypeLevel(funcDecl.modifiers)
    && !hasOption(attribute, named: "concurrent", optionType: "JSOptions")
    && asyncVariantOption(of: attribute) == nil
    && !funcDecl.signature.parameterClause.parameters.contains(where: isRuntimeParameter)
    && !usesJavaScriptThreadBoundType(funcDecl)
    && nonMainGlobalActorAttribute(of: funcDecl) == nil
    && !funcDecl.signature.parameterClause.parameters.contains(where: isNonSendableClosureParameter)
}

/// Whether `@ExpoView` binds the `@JS` property to JavaScript: a `nonisolated` instance property that isn't `lazy`
/// or `.cached`, and has no `async` getter. `@JS` reports each of the others.
private func isBindableViewProperty(_ varDecl: VariableDeclSyntax, attribute: AttributeSyntax) -> Bool {
  return isNonisolated(varDecl.modifiers)
    && !isTypeLevel(varDecl.modifiers)
    && !isLazy(varDecl.modifiers)
    && !hasCachedOption(attribute)
    && !hasUnsupportedJSSignature(varDecl)
    && !varDecl.bindings.contains { asyncGetterSpecifier($0) != nil }
}

/// Whether the modifiers make the member `nonisolated`, also as `nonisolated(unsafe)`.
internal func isNonisolated(_ modifiers: DeclModifierListSyntax) -> Bool {
  return modifiers.contains { $0.name.tokenKind == .keyword(.nonisolated) }
}

/// Whether the parameter takes a closure whose type isn't `@Sendable`, which `@JS` reports on a view.
private func isNonSendableClosureParameter(_ parameter: FunctionParameterSyntax) -> Bool {
  guard let closure = JSClosureType(SpecifiedType(parameter.type).type) else {
    return false
  }
  return !closure.attributes.contains { expoAttributeName(of: $0) == "Sendable" }
}
