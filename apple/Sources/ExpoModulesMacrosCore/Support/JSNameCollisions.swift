import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// Reports each `@JS` member whose JavaScript name or symbol an earlier `@JS` member already binds on the
/// same JavaScript object. A symbol never collides with a string name. Pass the members of one object only: a shared object's static members bind onto
/// the constructor and its instance members onto the prototype, so the two sets are checked separately.
internal func diagnoseJSNameCollisions(
  functions: [JSFunction],
  properties: [JSProperty],
  in context: some MacroExpansionContext
) {
  // Each member binds with its own `setProperty` or `defineProperty` call, so of two members with one
  // name, JavaScript would reach only one. Members are compared in source order, so the error lands on
  // every member after the first, whichever kind each one is.
  let members = functions.map(BoundMember.init(function:)) + properties.map(BoundMember.init(property:))
  var firstMembers: [JSMemberKey: BoundMember] = [:]

  for member in members.sorted(by: { $0.nameToken.position < $1.nameToken.position }) {
    guard let first = firstMembers[member.key] else {
      firstMembers[member.key] = member
      continue
    }
    let renaming =
      first.renaming == member.renaming ? first.renaming : "\(first.renaming) or \(member.renaming)"
    context.diagnose(
      Diagnostic(
        node: member.nameToken,
        message: JSNameCollisionMessage(
          "The JavaScript \(member.keyKind) '\(member.key.description)' is already bound by an earlier \(first.kind). A JavaScript object holds one member per \(member.keyKind), so JavaScript could reach only one of them. Give one of them another \(member.keyKind) with \(renaming)"
        ),
        notes: [
          Note(
            node: Syntax(first.nameToken),
            message: JSNameCollisionNote("'\(member.key.description)' is first bound here")
          )
        ]
      )
    )
  }
}

/// The JavaScript object that a set of `@JS` members binds onto, for `diagnoseReservedJSNames`.
internal enum JSBindingTarget {
  /// The module object of an `@ExpoModule` class.
  case module
  /// The prototype of a shared object class, which holds the instance members.
  case prototype
  /// The constructor of a shared object class, which holds the static members.
  case constructor
  /// The object with the `@JS` members of a view, which the React component of the view adds to the prototype
  /// chain of each host instance.
  case view

  /// The names that JavaScript or React Native already gives a meaning on this object, with what binding
  /// a member under one would break.
  var reservedNames: [String: String] {
    let proto = "setting '__proto__' on an object replaces its prototype instead of adding a member"
    switch self {
    case .module:
      return ["__proto__": proto]
    case .prototype:
      return [
        "__proto__": proto,
        "constructor": "a member named 'constructor' replaces the prototype's reference to the class",
      ]
    case .view:
      var names = JSBindingTarget.prototype.reservedNames
      for name in hostInstanceMemberNames {
        names[name] =
          "the ref of every native view already has a member named '\(name)' from React Native, and this one would replace it"
      }
      return names
    case .constructor:
      return [
        "__proto__": proto,
        "prototype": "a static member named 'prototype' replaces the prototype that holds the instance members",
      ]
    }
  }

  /// Whether a function can have the reserved name on this object.
  func allowsFunction(named jsName: String) -> Bool {
    return self == .view && replaceableHostFunctionNames.contains(jsName)
  }
}

// @ref LLP 0007#host-instance-members -- Why a `@JS` member of a view with one of these names is an error
/// The names of the members that React Native gives every host instance, which is what the ref of a view gets:
/// those of `ReactNativeElement`, `ReadOnlyElement` and `ReadOnlyNode` (`src/private/webapis/dom/nodes` in React
/// Native 0.89).
private let hostInstanceMemberNames: Set<String> = [
  // ReactNativeElement
  "blur", "focus", "measure", "measureInWindow", "measureLayout", "offsetHeight", "offsetLeft", "offsetParent",
  "offsetTop", "offsetWidth", "setNativeProps",
  // ReadOnlyElement
  "childElementCount", "children", "clientHeight", "clientLeft", "clientTop", "clientWidth", "firstElementChild",
  "getBoundingClientRect", "hasPointerCapture", "id", "lastElementChild", "nextElementSibling",
  "previousElementSibling", "releasePointerCapture", "scrollHeight", "scrollLeft", "scrollTop", "scrollWidth",
  "setPointerCapture", "tagName",
  // ReadOnlyNode
  "childNodes", "compareDocumentPosition", "contains", "firstChild", "getRootNode", "hasChildNodes", "isConnected",
  "lastChild", "nextSibling", "nodeName", "nodeType", "nodeValue", "ownerDocument", "parentElement", "parentNode",
  "previousSibling", "textContent",
]

// @ref LLP 0007#focus-and-blur -- Why a function can have these names, and a property can't
/// The names of the host functions that a `@JS` function of a view can replace.
private let replaceableHostFunctionNames: Set<String> = ["blur", "focus"]

/// Reports each `@JS` member whose JavaScript name JavaScript or React Native already gives a meaning on the
/// object that the member binds onto, such as `constructor` on a shared object's prototype, or `measure` on a view.
internal func diagnoseReservedJSNames(
  functions: [JSFunction],
  properties: [JSProperty],
  on target: JSBindingTarget,
  in context: some MacroExpansionContext
) {
  let members = functions.map(BoundMember.init(function:)) + properties.map(BoundMember.init(property:))
  let reservedNames = target.reservedNames
  for member in members {
    // A symbol key never means anything else on the object.
    guard case .name(let jsName) = member.key, let reason = reservedNames[jsName] else {
      continue
    }
    if member.isFunction && target.allowsFunction(named: jsName) {
      continue
    }
    context.diagnose(
      Diagnostic(
        node: member.nameToken,
        message: ReservedJSNameMessage(
          "The JavaScript name '\(jsName)' can't be bound: \(reason). Give the \(member.kind) another name with \(member.renaming)"
        )
      )
    )
  }
}

/// Reports any `@JS` member nested inside an `#if` block of a class body, and any member whose `@JS` attribute is
/// inside an `#if` in its attribute list. `@ExpoModule`, `@SharedObject`, and `@JSClass` inspect only top-level members
/// of the class body, and don't evaluate the condition around such an attribute, so the member would
/// otherwise be silently omitted from JavaScript.
internal func diagnoseJSInIfConfig(in memberBlock: MemberBlockSyntax, in context: some MacroExpansionContext) {
  for member in memberBlock.members {
    guard let ifConfig = member.decl.as(IfConfigDeclSyntax.self) else {
      let attributes = memberAttributes(of: member.decl)
      if attributes.firstAttribute(named: "JS") == nil,
        let attribute = attributes.firstAttributeInAnyClause(named: "JS")
      {
        context.diagnose(
          Diagnostic(
            node: attribute,
            message: JSInIfConfigMessage(
              "A @JS attribute can't be inside '#if': the class macro doesn't evaluate the condition, so this member wouldn't be bound to JavaScript. Move @JS out of the '#if', and put an '#if' inside the member body instead"
            )
          )
        )
      }
      continue
    }
    for clause in ifConfig.clauses {
      guard case .decls(let declarations) = clause.elements else {
        continue
      }
      for nested in flattenedMembers(declarations) {
        guard let attribute = memberAttributes(of: nested.decl).firstAttributeInAnyClause(named: "JS") else {
          continue
        }
        context.diagnose(
          Diagnostic(
            node: attribute,
            message: JSInIfConfigMessage(
              "A @JS member can't be declared inside '#if': @ExpoModule, @SharedObject and @JSClass bind only top-level members of the class body, so this member wouldn't be bound to JavaScript. Move the '#if' inside the member body instead"
            )
          )
        )
      }
    }
  }
}

/// Reports a class with `@JS` members whose class macros are in `#if` clauses with different global actors, such as
/// `#if os(iOS) @MainActor @SharedObject #else @SharedObject #endif`. The binding of a member depends on the isolation
/// of the class, and `@JS` checks the member without knowing which clause is active.
internal func diagnoseConditionalGlobalActor(of classDecl: ClassDeclSyntax, in context: some MacroExpansionContext) {
  guard let attribute = classDecl.attributes.globalActorOfSomeClassMacros(),
    classDecl.memberBlock.members.contains(where: { memberHasJSAttribute($0.decl) })
  else {
    return
  }
  let name = attribute.attributeName.trimmedDescription
  context.diagnose(
    Diagnostic(
      node: attribute,
      message: ConditionalGlobalActorMessage(
        "'@\(name)' applies with only some of the macros that '#if' gives class '\(classDecl.name.text)', so its @JS members can't be checked for each build. Write '@\(name)' outside the '#if', or in each clause that has a macro"
      )
    )
  )
}

/// Reports each `@Event` property of a class body whose JavaScript event name an earlier `@Event`
/// property already uses. Both properties emit under that name, so a listener can't tell which one fired.
///
/// An `@Event` inside an `#if` in the attribute list is compared only with the ones outside, which are in every build.
/// Two of them may never be in the same build.
internal func diagnoseEventNameCollisions(in memberBlock: MemberBlockSyntax, in context: some MacroExpansionContext) {
  var firstEvents: [String: TokenSyntax] = [:]
  var firstConditionalEvents: [String: TokenSyntax] = [:]

  for member in memberBlock.members {
    guard let varDecl = member.decl.as(VariableDeclSyntax.self),
      let nameToken = varDecl.bindings.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier
    else {
      continue
    }
    if let attribute = varDecl.attributes.firstAttribute(named: "Event") {
      guard let jsName = eventJSName(of: varDecl, attribute: attribute) else {
        continue
      }
      if let first = firstEvents[jsName] ?? firstConditionalEvents[jsName] {
        context.diagnose(eventNameCollisionDiagnostic(of: nameToken, jsName: jsName, first: first))
      } else {
        firstEvents[jsName] = nameToken
      }
      continue
    }
    let jsNames = Set(
      varDecl.attributes.attributesInAnyClause(named: "Event").compactMap { eventJSName(of: varDecl, attribute: $0) }
    )
    for jsName in jsNames.sorted() {
      if let first = firstEvents[jsName] {
        context.diagnose(eventNameCollisionDiagnostic(of: nameToken, jsName: jsName, first: first))
      } else if firstConditionalEvents[jsName] == nil {
        firstConditionalEvents[jsName] = nameToken
      }
    }
  }
}

private func eventNameCollisionDiagnostic(of nameToken: TokenSyntax, jsName: String, first: TokenSyntax) -> Diagnostic {
  return Diagnostic(
    node: nameToken,
    message: EventNameCollisionMessage(
      "The event name '\(jsName)' is already used by the earlier @Event '\(first.text)'. Both properties emit the same event, so a JavaScript listener can't tell them apart. Give one of them another name with @Event(\"...\")"
    ),
    notes: [
      Note(
        node: Syntax(first),
        message: JSNameCollisionNote("'\(jsName)' is first used here", id: "event-name-collision-first")
      )
    ]
  )
}

private struct BoundMember {
  let key: JSMemberKey
  let isFunction: Bool
  /// How the message names the member, such as `@JS function`.
  let kind: String
  /// The spelling that gives the member another JavaScript name.
  let renaming: String
  let nameToken: TokenSyntax

  init(function: JSFunction) {
    // A `.withAsync` variant takes its JavaScript name from the option, not from `@JS("...")`.
    self.key = function.key
    self.isFunction = true
    self.kind = function.isAsyncVariant ? "'.withAsync' variant" : "@JS function"
    self.renaming = function.isAsyncVariant ? ".withAsync(\"...\")" : Self.renaming(of: function.key)
    self.nameToken = function.nameToken
  }

  init(property: JSProperty) {
    self.key = property.key
    self.isFunction = false
    self.kind = "@JS property"
    self.renaming = Self.renaming(of: property.key)
    self.nameToken = property.nameToken
  }

  /// How the message names the key: `name` or `symbol`.
  var keyKind: String {
    return key.isSymbol ? "symbol" : "name"
  }

  private static func renaming(of key: JSMemberKey) -> String {
    return key.isSymbol ? "@JS(symbol: ...)" : "@JS(\"...\")"
  }
}

private struct JSNameCollisionMessage: ExpoDiagnosticMessage {
  let message: String
  let id = "js-name-collision"
  let severity: DiagnosticSeverity = .error

  init(_ message: String) {
    self.message = message
  }
}

private struct ReservedJSNameMessage: ExpoDiagnosticMessage {
  let message: String
  let id = "js-reserved-name"
  let severity: DiagnosticSeverity = .error

  init(_ message: String) {
    self.message = message
  }
}

private struct JSInIfConfigMessage: ExpoDiagnosticMessage {
  let message: String
  let id = "js-in-if-config"
  let severity: DiagnosticSeverity = .error

  init(_ message: String) {
    self.message = message
  }
}

private struct ConditionalGlobalActorMessage: ExpoDiagnosticMessage {
  let message: String
  let id = "class-conditional-global-actor"
  let severity: DiagnosticSeverity = .error

  init(_ message: String) {
    self.message = message
  }
}

private struct EventNameCollisionMessage: ExpoDiagnosticMessage {
  let message: String
  let id = "event-name-collision"
  let severity: DiagnosticSeverity = .warning

  init(_ message: String) {
    self.message = message
  }
}

private struct JSNameCollisionNote: NoteMessage {
  let message: String
  let noteID: MessageID

  init(_ message: String, id: String = "js-name-collision-first") {
    self.message = message
    self.noteID = MessageID(domain: "ExpoModulesMacros", id: id)
  }
}
