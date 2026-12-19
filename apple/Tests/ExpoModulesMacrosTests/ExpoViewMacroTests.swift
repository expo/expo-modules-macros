import ExpoModulesMacrosCore
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosGenericTestSupport
import Testing

private func assertExpansion(
  _ original: String,
  expandedSource expected: String,
  conformances: [TypeSyntax] = ["AnyNativeUIKitView", "AnyNativeSwiftUIView"],
  diagnostics: [DiagnosticSpec] = [],
  applyFixIts: [String]? = nil,
  fixedSource: String? = nil,
  fileID: StaticString = #fileID,
  filePath: StaticString = #filePath,
  line: UInt = #line,
  column: UInt = #column
) {
  assertMacroExpansion(
    original,
    expandedSource: expected,
    diagnostics: diagnostics,
    macroSpecs: ["ExpoView": MacroSpec(type: ExpoViewMacro.self, conformances: conformances)],
    applyFixIts: applyFixIts,
    fixedSource: fixedSource,
    indentationWidth: .spaces(2),
    failureHandler: recordIssue,
    fileID: fileID,
    filePath: filePath,
    line: line,
    column: column
  )
}

private let nonisolatedDeinitMessage =
  "The deinit of an @ExpoView class must run on the main actor, like the deinit of ExpoNativeView. Change it to `isolated deinit`"

private let nonisolatedClassDeinitMessage =
  "The deinit of an @ExpoView class must run on the main actor, like the deinit of ExpoNativeView. Remove `nonisolated` from the class and use `isolated deinit`, or use `@MainActor deinit`, which in a nonisolated class needs iOS 18.4, macOS 15.4 or tvOS 18.4"

@Suite("@ExpoView macro")
struct ExpoViewMacroTests {
  @Test
  func `The generic argument becomes the Props typealias`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff) {
          backgroundColor = props.color
        }
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) {
            backgroundColor = props.color
          }

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `didUpdateProps with another parameter type produces a warning with a fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(_ diff: OtherProps.Diff) {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: OtherProps.Diff) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning,
          fixIts: [FixItSpec(message: "Change the parameter to '_ diff: CardProps.Diff'")]
        )
      ],
      applyFixIts: ["Change the parameter to '_ diff: CardProps.Diff'"],
      fixedSource: """
        @ExpoView<CardProps>
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) {}
        }
        """
    )
  }

  @Test
  func `didUpdateProps with a parameter label produces a warning with a fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(diff: CardProps.Diff) {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(diff: CardProps.Diff) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning,
          fixIts: [FixItSpec(message: "Change the parameter to '_ diff: CardProps.Diff'")]
        )
      ],
      applyFixIts: ["Change the parameter to '_ diff: CardProps.Diff'"],
      fixedSource: """
        @ExpoView<CardProps>
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) {}
        }
        """
    )
  }

  @Test
  func `An async, throwing or returning didUpdateProps produces a warning without a fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class AsyncCardView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff) async {}
      }

      @ExpoView<CardProps>
      class ThrowingCardView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff) throws {}
      }

      @ExpoView<CardProps>
      class ReturningCardView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff) -> Bool { true }
      }
      """,
      expandedSource: """
        class AsyncCardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) async {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        class ThrowingCardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) throws {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        class ReturningCardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) -> Bool { true }

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension AsyncCardView: AnyNativeUIKitView {
        }

        extension ThrowingCardView: AnyNativeUIKitView {
        }

        extension ReturningCardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning
        ),
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 8,
          column: 8,
          severity: .warning
        ),
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 13,
          column: 8,
          severity: .warning
        ),
      ]
    )
  }

  @Test
  func `didUpdateProps that returns Void gets no warning`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff) -> Void {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) -> Void {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `didUpdateProps that takes the generic diff or Props.Diff gets no warning`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(_ diff: PropsDiff<CardProps>) {}
      }

      @ExpoView<CardProps>
      class OtherCardView: ExpoNativeView {
        func didUpdateProps(_ diff: Props.Diff) {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: PropsDiff<CardProps>) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        class OtherCardView: ExpoNativeView {
          func didUpdateProps(_ diff: Props.Diff) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension OtherCardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A final class is supported`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A name argument becomes the _jsName static`() {
    assertExpansion(
      """
      @ExpoView<CardProps>("FancyCard")
      final class CardView: ExpoNativeView {
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {

          public typealias Props = CardProps

          public nonisolated static let _jsName = "FancyCard"

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A qualified props type is carried through verbatim`() {
    assertExpansion(
      """
      @ExpoView<MyModule.CardProps>
      class CardView: ExpoNativeView {
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {

          public typealias Props = MyModule.CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A view inheriting from ExpoNativeView and a protocol is accepted`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView, Identifiable {
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView, Identifiable {

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A class that already conforms to AnyNativeUIKitView gets no second conformance`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView, AnyNativeUIKitView {
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView, AnyNativeUIKitView {

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        """
    )
  }

  @Test
  func `A class without a deinit gets an isolated deinit`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      public final class CardView: ExpoNativeView {
        private var title = ""
      }
      """,
      expandedSource: """
        public final class CardView: ExpoNativeView {
          private var title = ""

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A class with its own isolated deinit gets no second deinit`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      public final class CardView: ExpoNativeView {
        isolated deinit {
          print("released")
        }
      }
      """,
      expandedSource: """
        public final class CardView: ExpoNativeView {
          isolated deinit {
            print("released")
          }

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A nonisolated class gets no deinit and keeps its own`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      public nonisolated final class CardView: ExpoNativeView {
      }

      @ExpoView<CardProps>
      nonisolated final class OtherView: ExpoNativeView {
        @MainActor deinit {}
      }

      @ExpoView<CardProps>
      nonisolated(unsafe) final class UnsafeView: ExpoNativeView {
      }
      """,
      expandedSource: """
        public nonisolated final class CardView: ExpoNativeView {

          public typealias Props = CardProps
        }
        nonisolated final class OtherView: ExpoNativeView {
          @MainActor deinit {}

          public typealias Props = CardProps
        }
        nonisolated(unsafe) final class UnsafeView: ExpoNativeView {

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension OtherView: AnyNativeUIKitView {
        }

        extension UnsafeView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A deinit of a nonisolated class without @MainActor gets a fix-it that marks it @MainActor`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      nonisolated final class CardView: ExpoNativeView {
        deinit {}
      }

      @ExpoView<CardProps>
      nonisolated final class IsolatedView: ExpoNativeView {
        isolated deinit {}
      }

      @ExpoView<CardProps>
      nonisolated final class NonisolatedView: ExpoNativeView {
        nonisolated
        deinit {}
      }
      """,
      expandedSource: """
        nonisolated final class CardView: ExpoNativeView {
          deinit {}

          public typealias Props = CardProps
        }
        nonisolated final class IsolatedView: ExpoNativeView {
          isolated deinit {}

          public typealias Props = CardProps
        }
        nonisolated final class NonisolatedView: ExpoNativeView {
          nonisolated
          deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension IsolatedView: AnyNativeUIKitView {
        }

        extension NonisolatedView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedClassDeinitMessage,
          line: 3,
          column: 3,
          fixIts: [FixItSpec(message: "Mark the deinit '@MainActor'")]
        ),
        DiagnosticSpec(
          message: nonisolatedClassDeinitMessage,
          line: 8,
          column: 12,
          fixIts: [FixItSpec(message: "Replace 'isolated' with '@MainActor'")]
        ),
        DiagnosticSpec(
          message: nonisolatedClassDeinitMessage,
          line: 14,
          column: 3,
          fixIts: [FixItSpec(message: "Replace 'nonisolated' with '@MainActor'")]
        ),
      ],
      applyFixIts: [
        "Mark the deinit '@MainActor'", "Replace 'isolated' with '@MainActor'",
        "Replace 'nonisolated' with '@MainActor'",
      ],
      fixedSource: """
        @ExpoView<CardProps>
        nonisolated final class CardView: ExpoNativeView {
          @MainActor deinit {}
        }

        @ExpoView<CardProps>
        nonisolated final class IsolatedView: ExpoNativeView {
          @MainActor deinit {}
        }

        @ExpoView<CardProps>
        nonisolated final class NonisolatedView: ExpoNativeView {
          @MainActor
          deinit {}
        }
        """
    )
  }

  @Test
  func `A class with its deinit only under #if gets one in a #if for the other configurations`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        #if DEBUG // Logs the release.
        isolated deinit {
          print("released")
        }
        #endif
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          #if DEBUG // Logs the release.
          isolated deinit {
            print("released")
          }
          #endif

          public typealias Props = CardProps

          #if !DEBUG
          isolated deinit {
          }
          #endif
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A nonisolated class with its deinit only under #if gets no deinit for the other configurations`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      nonisolated final class CardView: ExpoNativeView {
        #if DEBUG
        @MainActor deinit {}
        #endif
      }
      """,
      expandedSource: """
        nonisolated final class CardView: ExpoNativeView {
          #if DEBUG
          @MainActor deinit {}
          #endif

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A deinit that isn't isolated produces an error with a fix-it that marks it isolated`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        deinit {
          print("released")
        }
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          deinit {
            print("released")
          }

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 3,
          column: 3,
          fixIts: [FixItSpec(message: "Mark the deinit 'isolated'")]
        )
      ],
      applyFixIts: ["Mark the deinit 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          isolated deinit {
            print("released")
          }
        }
        """
    )
  }

  @Test
  func `A nonisolated deinit produces an error with a fix-it that replaces nonisolated`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        nonisolated deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          nonisolated deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 3,
          column: 15,
          fixIts: [FixItSpec(message: "Replace 'nonisolated' with 'isolated'")]
        )
      ],
      applyFixIts: ["Replace 'nonisolated' with 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          isolated deinit {}
        }
        """
    )
  }

  @Test
  func `A deinit in an #if clause that isn't isolated produces an error with a fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        #if DEBUG
        @available(*, deprecated)
        deinit {}
        #endif
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          #if DEBUG
          @available(*, deprecated)
          deinit {}
          #endif

          public typealias Props = CardProps

          #if !DEBUG
          isolated deinit {
          }
          #endif
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 5,
          column: 3,
          fixIts: [FixItSpec(message: "Mark the deinit 'isolated'")]
        )
      ],
      applyFixIts: ["Mark the deinit 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          #if DEBUG
          @available(*, deprecated)
          isolated deinit {}
          #endif
        }
        """
    )
  }

  @Test
  func `A @MainActor deinit is accepted`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        @MainActor deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          @MainActor deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A deinit isolated to another global actor produces an error without a fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        @JavaScriptActor deinit {}
      }

      @ExpoView<CardProps>
      final class BackgroundView: ExpoNativeView {
        @objc @Background deinit {}
      }

      @ExpoView<CardProps>
      nonisolated final class OtherView: ExpoNativeView {
        @Workers.Background deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          @JavaScriptActor deinit {}

          public typealias Props = CardProps
        }
        final class BackgroundView: ExpoNativeView {
          @objc @Background deinit {}

          public typealias Props = CardProps
        }
        nonisolated final class OtherView: ExpoNativeView {
          @Workers.Background deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension BackgroundView: AnyNativeUIKitView {
        }

        extension OtherView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(message: nonisolatedDeinitMessage, line: 3, column: 20),
        DiagnosticSpec(message: nonisolatedDeinitMessage, line: 8, column: 21),
        DiagnosticSpec(message: nonisolatedClassDeinitMessage, line: 13, column: 23),
      ]
    )
  }

  @Test
  func `A deinit with a lowercase attribute still gets the fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        @objc deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          @objc deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 3,
          column: 9,
          fixIts: [FixItSpec(message: "Mark the deinit 'isolated'")]
        )
      ],
      applyFixIts: ["Mark the deinit 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          @objc isolated deinit {}
        }
        """
    )
  }

  @Test
  func `Module-qualified @MainActor deinits are accepted`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        @Swift.MainActor deinit {}
      }

      @ExpoView<CardProps>
      final class OtherView: ExpoNativeView {
        @_Concurrency.MainActor deinit {}
      }

      @ExpoView<CardProps>
      final class SelectorView: ExpoNativeView {
        @_Concurrency::MainActor deinit {}
      }

      @ExpoView<CardProps>
      final class SwiftSelectorView: ExpoNativeView {
        @Swift::MainActor deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          @Swift.MainActor deinit {}

          public typealias Props = CardProps
        }
        final class OtherView: ExpoNativeView {
          @_Concurrency.MainActor deinit {}

          public typealias Props = CardProps
        }
        final class SelectorView: ExpoNativeView {
          @_Concurrency::MainActor deinit {}

          public typealias Props = CardProps
        }
        final class SwiftSelectorView: ExpoNativeView {
          @Swift::MainActor deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension OtherView: AnyNativeUIKitView {
        }

        extension SelectorView: AnyNativeUIKitView {
        }

        extension SwiftSelectorView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A nonisolated(unsafe) deinit gets a fix-it that replaces it with isolated`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        nonisolated(unsafe) deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          nonisolated(unsafe) deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 3,
          column: 23,
          fixIts: [FixItSpec(message: "Replace 'nonisolated(unsafe)' with 'isolated'")]
        )
      ],
      applyFixIts: ["Replace 'nonisolated(unsafe)' with 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          isolated deinit {}
        }
        """
    )
  }

  @Test
  func `The deinit fix-its keep a comment before the deinit and a modifier on its own line`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        /// Releases the card.
        deinit {}
      }

      @ExpoView<CardProps>
      final class OtherView: ExpoNativeView {
        nonisolated
        deinit {}
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          /// Releases the card.
          deinit {}

          public typealias Props = CardProps
        }
        final class OtherView: ExpoNativeView {
          nonisolated
          deinit {}

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }

        extension OtherView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 4,
          column: 3,
          fixIts: [FixItSpec(message: "Mark the deinit 'isolated'")]
        ),
        DiagnosticSpec(
          message: nonisolatedDeinitMessage,
          line: 10,
          column: 3,
          fixIts: [FixItSpec(message: "Replace 'nonisolated' with 'isolated'")]
        ),
      ],
      applyFixIts: ["Mark the deinit 'isolated'", "Replace 'nonisolated' with 'isolated'"],
      fixedSource: """
        @ExpoView<CardProps>
        final class CardView: ExpoNativeView {
          /// Releases the card.
          isolated deinit {}
        }

        @ExpoView<CardProps>
        final class OtherView: ExpoNativeView {
          isolated
          deinit {}
        }
        """
    )
  }

  @Test
  func `A #elseif without an #else gets a deinit for the configurations of neither clause`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      public final class CardView: ExpoNativeView {
        #if os(iOS)
        isolated deinit {}
        #elseif os(macOS) || os(tvOS)
        isolated deinit {}
        #endif
      }
      """,
      expandedSource: """
        public final class CardView: ExpoNativeView {
          #if os(iOS)
          isolated deinit {}
          #elseif os(macOS) || os(tvOS)
          isolated deinit {}
          #endif

          public typealias Props = CardProps

          #if !(os(iOS) || os(macOS) || os(tvOS))
          isolated deinit {
          }
          #endif
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `An empty #if clause gets a deinit for its configurations`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      final class CardView: ExpoNativeView {
        #if DEBUG
        #else
        isolated deinit {}
        #endif
      }
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {
          #if DEBUG
          #else
          isolated deinit {}
          #endif

          public typealias Props = CardProps

          #if DEBUG
          isolated deinit {
          }
          #endif
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A deinit missing from a nested #if clause gets one in a #if for that configuration`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      open class CardView: ExpoNativeView {
        #if DEBUG
        isolated deinit {}
        #else
        #if os(macOS)
        isolated deinit {}
        #endif
        #endif
      }
      """,
      expandedSource: """
        open class CardView: ExpoNativeView {
          #if DEBUG
          isolated deinit {}
          #else
          #if os(macOS)
          isolated deinit {}
          #endif
          #endif

          public typealias Props = CardProps

          #if !(DEBUG || os(macOS))
          isolated deinit {
          }
          #endif
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A class with a deinit in every #if configuration gets no second deinit`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      public final class CardView: ExpoNativeView {
        #if DEBUG
        isolated deinit {
          print("released")
        }
        #elseif os(macOS)
        #if canImport(AppKit)
        isolated deinit {}
        #else
        @MainActor deinit {}
        #endif
        #else
        isolated deinit {}
        #endif
      }
      """,
      expandedSource: """
        public final class CardView: ExpoNativeView {
          #if DEBUG
          isolated deinit {
            print("released")
          }
          #elseif os(macOS)
          #if canImport(AppKit)
          isolated deinit {}
          #else
          @MainActor deinit {}
          #endif
          #else
          isolated deinit {}
          #endif

          public typealias Props = CardProps
        }

        extension CardView: AnyNativeUIKitView {
        }
        """
    )
  }

  @Test
  func `A SwiftUI view struct gets no deinit`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        var body: some View {
          Text(props.title)
        }
      }
      """,
      expandedSource: """
        struct SliderView: View {
          var body: some View {
            Text(props.title)
          }

          public typealias Props = SliderProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }

        extension SliderView: AnyNativeSwiftUIView {
        }
        """
    )
  }

  @Test
  func `Applying @ExpoView to an enum produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      enum CardView {
      }
      """,
      expandedSource: """
        enum CardView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView can only be applied to a class or a struct",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A SwiftUI view struct gets the props, the children, the app context and the initializer`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        @State private var isEditing = false

        var body: some View {
          Text(props.title)
        }
      }
      """,
      expandedSource: """
        struct SliderView: View {
          @State private var isEditing = false

          var body: some View {
            Text(props.title)
          }

          public typealias Props = SliderProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }

        extension SliderView: AnyNativeSwiftUIView {
        }
        """
    )
  }

  @Test
  func `A name argument on a struct becomes the _jsName static`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>("Slider")
      struct SliderView: SwiftUI.View {
        var body: some View {
          EmptyView()
        }
      }
      """,
      expandedSource: """
        struct SliderView: SwiftUI.View {
          var body: some View {
            EmptyView()
          }

          public typealias Props = SliderProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }

          public nonisolated static let _jsName = "Slider"
        }

        extension SliderView: AnyNativeSwiftUIView {
        }
        """
    )
  }

  @Test
  func `A struct that already conforms to AnyNativeSwiftUIView gets no second conformance`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View, AnyNativeSwiftUIView {
      }
      """,
      expandedSource: """
        struct SliderView: View, AnyNativeSwiftUIView {

          public typealias Props = SliderProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }
        """
    )
  }

  @Test
  func `A struct without an inheritance clause produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView {
      }
      """,
      expandedSource: """
        struct SliderView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView struct must be a SwiftUI view. Add `: View` to the struct declaration",
          line: 2,
          column: 8,
          fixIts: [FixItSpec(message: "Conform to 'View'")]
        )
      ],
      applyFixIts: ["Conform to 'View'"],
      fixedSource: """
        @ExpoView<SliderProps>
        struct SliderView: View {
        }
        """
    )
  }

  @Test
  func `A generic struct without an inheritance clause keeps spacing in the View fix-it`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct Box<T> {
      }
      """,
      expandedSource: """
        struct Box<T> {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView struct must be a SwiftUI view. Add `: View` to the struct declaration",
          line: 2,
          column: 8,
          fixIts: [FixItSpec(message: "Conform to 'View'")]
        )
      ],
      applyFixIts: ["Conform to 'View'"],
      fixedSource: """
        @ExpoView<SliderProps>
        struct Box<T>: View {
        }
        """
    )
  }

  @Test
  func `A struct that conforms to other protocols only produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: Equatable {
      }
      """,
      expandedSource: """
        struct SliderView: Equatable {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView struct must be a SwiftUI view. Add `: View` to the struct declaration",
          line: 2,
          column: 8,
          fixIts: [FixItSpec(message: "Conform to 'View'")]
        )
      ],
      applyFixIts: ["Conform to 'View'"],
      fixedSource: """
        @ExpoView<SliderProps>
        struct SliderView: Equatable, View {
        }
        """
    )
  }

  @Test
  func `A struct that declares props produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        let props: SliderProps
      }
      """,
      expandedSource: """
        struct SliderView: View {
          let props: SliderProps
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes `props` for a SwiftUI view, but this struct already declares it. Remove or rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A struct that declares appContext produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        @Environment(\\.appContext) var appContext
      }
      """,
      expandedSource: """
        struct SliderView: View {
          @Environment(\\.appContext) var appContext
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes `appContext` for a SwiftUI view, but this struct already declares it. Remove or rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A struct that declares the initializer produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        init(props: SliderProps, children: ExpoSwiftUI.Children, appContext: AppContext?) {}
      }
      """,
      expandedSource: """
        struct SliderView: View {
          init(props: SliderProps, children: ExpoSwiftUI.Children, appContext: AppContext?) {}
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes `init(props:children:appContext:)` for a SwiftUI view, but this struct already declares it. Remove or rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A struct can declare an initializer without the app context`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView: View {
        init(props: SliderProps, children: ExpoSwiftUI.Children) {
          self.init(props: props, children: children, appContext: nil)
        }
      }
      """,
      expandedSource: """
        struct SliderView: View {
          init(props: SliderProps, children: ExpoSwiftUI.Children) {
            self.init(props: props, children: children, appContext: nil)
          }

          public typealias Props = SliderProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }

        extension SliderView: AnyNativeSwiftUIView {
        }
        """
    )
  }

  @Test
  func `A generic view struct produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<SliderProps>
      struct SliderView<Label: View>: View {
      }
      """,
      expandedSource: """
        struct SliderView<Label: View>: View {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView does not support generic structs: a view registered with @ExpoModule(views:) must be concrete",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A class not inheriting from ExpoNativeView produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: UIView {
      }
      """,
      expandedSource: """
        class CardView: UIView {
        }
        """,
      diagnostics: [
        // No fix-it: replacing a superclass the author chose isn't an edit the macro can make.
        DiagnosticSpec(
          message: "@ExpoView class must inherit from ExpoNativeView. Add `: ExpoNativeView` to the class declaration",
          line: 2,
          column: 7
        )
      ]
    )
  }

  @Test
  func `A class with no inheritance clause produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView {
      }
      """,
      expandedSource: """
        class CardView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView class must inherit from ExpoNativeView. Add `: ExpoNativeView` to the class declaration",
          line: 2,
          column: 7,
          fixIts: [FixItSpec(message: "Inherit from 'ExpoNativeView'")]
        )
      ],
      applyFixIts: ["Inherit from 'ExpoNativeView'"],
      fixedSource: """
        @ExpoView<CardProps>
        class CardView: ExpoNativeView {
        }
        """
    )
  }

  @Test
  func `A generic class without an inheritance clause keeps spacing in the ExpoNativeView fix-it`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class Box<T> {
      }
      """,
      expandedSource: """
        class Box<T> {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView class must inherit from ExpoNativeView. Add `: ExpoNativeView` to the class declaration",
          line: 2,
          column: 7,
          fixIts: [FixItSpec(message: "Inherit from 'ExpoNativeView'")]
        )
      ],
      applyFixIts: ["Inherit from 'ExpoNativeView'"],
      fixedSource: """
        @ExpoView<CardProps>
        class Box<T>: ExpoNativeView {
        }
        """
    )
  }

  @Test
  func `A bare attribute with no generic argument produces a diagnostic`() {
    // Core declares the macro generic, so this spelling normally fails type-checking before
    // expansion ("generic parameter 'Props' could not be inferred"). The macro still reports it,
    // so the message names the attribute if the declaration ever diverges.
    assertExpansion(
      """
      @ExpoView
      class CardView: ExpoNativeView {
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView requires its props type as a generic argument, as in `@ExpoView<MyViewProps>`",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A generic view class produces a diagnostic`() {
    // It would expand fine but could never be registered: `[CardView.self]` on a generic type
    // fails with "generic parameter 'T' could not be inferred".
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView<T>: ExpoNativeView {
      }
      """,
      expandedSource: """
        class CardView<T>: ExpoNativeView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView does not support generic classes: a view registered with @ExpoModule(views:) must be concrete",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `An existing Props typealias produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        typealias Props = Something
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          typealias Props = Something
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes a `Props` typealias, but this class already declares a typealias named 'Props'. Rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A nested type named Props produces a diagnostic`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        struct Props {
        }
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          struct Props {
          }
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes a `Props` typealias, but this class already declares a struct named 'Props'. Rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `A class inheriting indirectly is rejected`() {
    // A syntactic macro can't resolve `BaseCardView` to see that it is an ExpoNativeView, so the check
    // matches the class's own inheritance clause only. `@SharedObject` behaves the same way.
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: BaseCardView {
      }
      """,
      expandedSource: """
        class CardView: BaseCardView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message: "@ExpoView class must inherit from ExpoNativeView. Add `: ExpoNativeView` to the class declaration",
          line: 2,
          column: 7
        )
      ]
    )
  }

  @Test
  func `Separate-extension conformance emits no duplicate extension and accepts ExpoModulesCore.PropsDiff<Self.Props>`()
  {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(_ diff: ExpoModulesCore.PropsDiff<Self.Props>) {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(_ diff: ExpoModulesCore.PropsDiff<Self.Props>) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        """,
      conformances: []
    )
  }

  @Test
  func `didUpdateProps variadic, wildcard-only, multiline, and defaulted parameters produce clean fix-its`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class VariadicView: ExpoNativeView {
        func didUpdateProps(_ diff: CardProps.Diff...) {}
      }
      """,
      expandedSource: """
        class VariadicView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff...) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension VariadicView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning,
          fixIts: [FixItSpec(message: "Change the parameter to '_ diff: CardProps.Diff'")]
        )
      ],
      fixedSource: """
        @ExpoView<CardProps>
        class VariadicView: ExpoNativeView {
          func didUpdateProps(_ diff: CardProps.Diff) {}
        }
        """
    )

    assertExpansion(
      """
      @ExpoView<CardProps>
      class WildcardView: ExpoNativeView {
        func didUpdateProps(
          // keep comment
          _: CardProps = CardProps()
        ) {}
      }
      """,
      expandedSource: """
        class WildcardView: ExpoNativeView {
          func didUpdateProps(
            // keep comment
            _: CardProps = CardProps()
          ) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension WildcardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning,
          fixIts: [FixItSpec(message: "Change the parameter to '_: CardProps.Diff'")]
        )
      ],
      fixedSource: """
        @ExpoView<CardProps>
        class WildcardView: ExpoNativeView {
          func didUpdateProps(
            // keep comment
            _: CardProps.Diff
          ) {}
        }
        """
    )
  }

  @Test
  func `SwiftUI view accepts @preconcurrency View and static props, and rejects backticked Props collision`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      struct SliderView: @preconcurrency View {
        static let props = "meta"
        var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        struct SliderView: @preconcurrency View {
          static let props = "meta"
          var body: some View { EmptyView() }

          public typealias Props = CardProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }

        extension SliderView: AnyNativeSwiftUIView {
        }
        """
    )

    assertExpansion(
      """
      @ExpoView<CardProps>
      class CollidingView: ExpoNativeView {
        typealias `Props` = Int
      }
      """,
      expandedSource: """
        class CollidingView: ExpoNativeView {
          typealias `Props` = Int
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes a `Props` typealias, but this class already declares a typealias named 'Props'. Rename it",
          line: 1,
          column: 1
        )
      ]
    )
  }

  @Test
  func `Non-literal @ExpoView name arguments are diagnosed while nil and .none are accepted`() {
    assertExpansion(
      """
      @ExpoView<CardProps>(viewName)
      class FirstView: ExpoNativeView {}

      @ExpoView<CardProps>("Fancy\\(kind)")
      struct SecondView: View {
        var body: some View { EmptyView() }
      }

      @ExpoView<CardProps>(.none)
      class ThirdView: ExpoNativeView {}
      """,
      expandedSource: """
        class FirstView: ExpoNativeView {

          public typealias Props = CardProps

          isolated deinit {
          }
        }
        struct SecondView: View {
          var body: some View { EmptyView() }

          public typealias Props = CardProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }
        class ThirdView: ExpoNativeView {

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension FirstView: AnyNativeUIKitView {
        }

        extension SecondView: AnyNativeSwiftUIView {
        }

        extension ThirdView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView name must be a string literal without interpolation: the macro reads the view name from the source, so it can't be a variable, a constant or an interpolated string",
          line: 1,
          column: 22
        ),
        DiagnosticSpec(
          message:
            "@ExpoView name must be a string literal without interpolation: the macro reads the view name from the source, so it can't be a variable, a constant or an interpolated string",
          line: 4,
          column: 22
        ),
      ]
    )
  }

  @Test
  func `Labeled wildcard didUpdateProps fix-it rewrites to unlabeled wildcard without duplicating underscore`() {
    assertExpansion(
      """
      @ExpoView<CardProps>
      class CardView: ExpoNativeView {
        func didUpdateProps(diff _: CardProps) {}
      }
      """,
      expandedSource: """
        class CardView: ExpoNativeView {
          func didUpdateProps(diff _: CardProps) {}

          public typealias Props = CardProps

          isolated deinit {
          }
        }

        extension CardView: AnyNativeUIKitView {
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "'didUpdateProps' never runs, because it doesn't match the method that core calls: 'func didUpdateProps(_ diff: CardProps.Diff)', which isn't 'async', doesn't throw and returns nothing. Change the method to match it",
          line: 3,
          column: 8,
          severity: .warning,
          fixIts: [FixItSpec(message: "Change the parameter to '_: CardProps.Diff'")]
        )
      ],
      fixedSource: """
        @ExpoView<CardProps>
        class CardView: ExpoNativeView {
          func didUpdateProps(_: CardProps.Diff) {}
        }
        """
    )
  }

  @Test
  func `SwiftUI view with state generates StateType typealias, @ObservedObject var state, and state initializer`() {
    assertExpansion(
      """
      @ExpoView<TextFieldProps, TextFieldState>("TextField")
      public struct TextFieldView: View {
        public var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        public struct TextFieldView: View {
          public var body: some View { EmptyView() }

          public typealias Props = TextFieldProps

          public typealias StateType = TextFieldState

          public let props: Props

          @ObservedObject public var state: StateType

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, state: StateType, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.state = state
            self.children = children
            self.appContext = appContext
          }

          public nonisolated static let _jsName = "TextField"
        }

        extension TextFieldView: AnyNativeSwiftUIView {
        }
        """
    )
  }

  @Test
  func `@ExpoView<Props, State> rejects a UIKit class and detects StateType/state/init collisions on a SwiftUI struct`()
  {
    assertExpansion(
      """
      @ExpoView<CardProps, CardState>
      final class CardView: ExpoNativeView {}
      """,
      expandedSource: """
        final class CardView: ExpoNativeView {}
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView<Props, State> applies only to a SwiftUI view struct: a UIKit view class holds its own state and @JS members directly. Remove the second generic argument 'CardState'",
          line: 1,
          column: 1
        )
      ]
    )

    assertExpansion(
      """
      @ExpoView<CardProps, CardState>
      struct CollidingStateTypeView: View {
        typealias StateType = Int
        var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        struct CollidingStateTypeView: View {
          typealias StateType = Int
          var body: some View { EmptyView() }
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes a `StateType` typealias, but this struct already declares a typealias named 'StateType'. Rename it",
          line: 1,
          column: 1
        )
      ]
    )

    assertExpansion(
      """
      @ExpoView<CardProps, CardState>
      struct CollidingStatePropertyView: View {
        var state = 0
        var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        struct CollidingStatePropertyView: View {
          var state = 0
          var body: some View { EmptyView() }
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@ExpoView synthesizes `state` for a SwiftUI view, but this struct already declares it. Remove or rename it",
          line: 1,
          column: 1
        )
      ]
    )

    // A stateless SwiftUI view that declares `StateType` collides with `AnyNativeSwiftUIView.StateType`.
    assertExpansion(
      """
      @ExpoView<CardProps>
      struct StatelessCollidingStateTypeView: View {
        enum StateType {}
        var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        struct StatelessCollidingStateTypeView: View {
          enum StateType {}
          var body: some View { EmptyView() }
        }
        """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "AnyNativeSwiftUIView reserves the `StateType` associated type, but this struct already declares a enum named 'StateType'. Rename it",
          line: 1,
          column: 1
        )
      ]
    )

    // A stateless SwiftUI view can still declare its own `state` property without colliding.
    assertExpansion(
      """
      @ExpoView<CardProps>
      struct StatelessWithStateVar: View {
        @State var state = 0
        var body: some View { EmptyView() }
      }
      """,
      expandedSource: """
        struct StatelessWithStateVar: View {
          @State var state = 0
          var body: some View { EmptyView() }

          public typealias Props = CardProps

          public let props: Props

          public let children: ExpoSwiftUI.Children

          public weak let appContext: AppContext?

          public init(props: Props, children: ExpoSwiftUI.Children, appContext: AppContext? = nil) {
            self.props = props
            self.children = children
            self.appContext = appContext
          }
        }

        extension StatelessWithStateVar: AnyNativeSwiftUIView {
        }
        """
    )
  }
}
