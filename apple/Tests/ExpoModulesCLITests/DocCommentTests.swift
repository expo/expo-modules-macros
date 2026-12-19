import Foundation
import SwiftParser
import Testing

@testable import ExpoModulesCLI

/// Parses a source string and returns the exported surface the visitor extracts.
private func surface(_ source: String) -> SurfaceVisitor {
  let tree = Parser.parse(source: source)
  let visitor = SurfaceVisitor(file: "Test.swift", tree: tree)
  visitor.walk(tree)
  return visitor
}

/// The doc comments of the `@JS` functions of the first module in `source`, keyed by Swift name.
private func functionDocComments(_ source: String) throws -> [String: String?] {
  let module = try #require(surface(source).modules.first)
  return Dictionary(uniqueKeysWithValues: module.functions.map { ($0.name, $0.docComment) })
}

/// Runs a full `scanExports` over the given files, so the steps that join declarations from several
/// files run too, and returns the surface.
private func scannedSurface(_ files: [String: String]) throws -> ExportedSurface {
  let fileManager = FileManager.default
  let root = fileManager.temporaryDirectory.appendingPathComponent(
    "scanner-doc-comments-\(ProcessInfo.processInfo.globallyUniqueString)"
  )
  try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
  defer { try? fileManager.removeItem(at: root) }
  for (name, contents) in files {
    try contents.write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8)
  }
  return scanExports(paths: [root.path]).exports
}

@Suite("Doc comments: reading")
struct DocCommentReadingTests {
  @Test
  func `Reads /// lines without the markers and the indentation that they share`() throws {
    let docs = try functionDocComments(
      """
      @ExpoModule
      final class M {
        /// Plays the sound.
        ///
        /// For example:
        ///
        ///     play(volume: 1)
        ///
        /// - Parameter volume: From `0` to `1`.
        @JS func play(volume: Double) {}

        ///Without a space.
        ///  With two spaces.
        @JS func spaced() {}

        ///
        /// Between empty lines.
        ///
        @JS func padded() {}
      }
      """
    )
    #expect(
      docs["play"]
        == """
        Plays the sound.

        For example:

            play(volume: 1)

        - Parameter volume: From `0` to `1`.
        """
    )
    #expect(docs["spaced"] == "Without a space.\n  With two spaces.")
    // Empty lines at the start and the end are left out.
    #expect(docs["padded"] == "Between empty lines.")
  }

  @Test
  func `Reads a /** */ block without its markers and the * decoration`() throws {
    let docs = try functionDocComments(
      """
      @ExpoModule
      final class M {
        /**
         * Starts playback.
         *
         * - Returns: Whether it started.
         */
        @JS func decorated() -> Bool { true }

        /**
           Without decoration.
             Indented more.
         */
        @JS func undecorated() {}

        /** On one line. */
        @JS func inline() {}

        /** Starts on the first line,
            and goes on.
         */
        @JS func firstLine() {}

        /**
         Items:
         * one
         * two
         */
        @JS func list() {}

        /**
         **Bold** at the start.
         *Emphasis* at the start.
         */
        @JS func markdown() {}

        /**
         *
         * After a line with only the decoration.
         */
        @JS func emptyDecoratedLine() {}
      }
      """
    )
    #expect(docs["decorated"] == "Starts playback.\n\n- Returns: Whether it started.")
    #expect(docs["undecorated"] == "Without decoration.\n  Indented more.")
    #expect(docs["inline"] == "On one line.")
    #expect(docs["firstLine"] == "Starts on the first line,\nand goes on.")
    // A line that doesn't start with `*` shows that the block isn't decorated, so a list keeps its markers.
    #expect(docs["list"] == "Items:\n* one\n* two")
    // A `*` followed by text is Markdown, not the decoration, as for the compiler.
    #expect(docs["markdown"] == "**Bold** at the start.\n*Emphasis* at the start.")
    #expect(docs["emptyDecoratedLine"] == "After a line with only the decoration.")
  }

  @Test
  func `Keeps only the last group of doc comments, as the compiler does`() throws {
    let docs = try functionDocComments(
      """
      @ExpoModule
      final class M {
        /// The first group.

        /// The last group.
        @JS func groups() {}

        /// Before a regular comment.
        // A regular comment doesn't end the group.
        /// After a regular comment.
        @JS func regular() {}

        /// Separated by a blank line and a regular comment.

        // A regular comment.
        @JS func detached() {}

        /// A line group.
        /** Then a block. */
        @JS func mixed() {}

        /// Before a blank line and a regular comment.

        // A blank line before a regular comment doesn't end the group.
        /// After a regular comment.
        @JS func blankBeforeRegular() {}

        /// Before a regular comment and a blank line.
        // A blank line after a regular comment ends the group.

        /// After a blank line.
        @JS func blankAfterRegular() {}
      }
      """
    )
    #expect(docs["groups"] == "The last group.")
    #expect(docs["regular"] == "Before a regular comment.\nAfter a regular comment.")
    #expect(docs["detached"] == "Separated by a blank line and a regular comment.")
    #expect(docs["mixed"] == "A line group.\nThen a block.")
    #expect(docs["blankBeforeRegular"] == "Before a blank line and a regular comment.\nAfter a regular comment.")
    #expect(docs["blankAfterRegular"] == "After a blank line.")
  }

  @Test
  func `Reads no doc comment after the attributes or the modifiers, or from a regular comment`() throws {
    let docs = try functionDocComments(
      """
      @ExpoModule
      final class M {
        @JS
        /// After the attribute.
        func afterAttribute() {}

        @JS public
        /// After the modifier.
        func afterModifier() {}

        // A regular comment.
        /* A regular block. */
        @JS func regular() {}

        ///
        @JS func empty() {}

        @JS func none() {}
      }
      """
    )
    #expect(docs.count == 5)
    #expect(docs.values.allSatisfy { $0 == nil })
  }

  @Test
  func `Reads no doc comment from a /// comment at the end of a line of code`() throws {
    let status = try #require(
      surface(
        """
        enum Status: String, Enumerable {
          case idle /// Nothing plays.
          case playing
        }
        """
      ).enums.first
    )
    // The compiler gives the comment to `playing`. The scanner doesn't, because the comment is in the
    // trailing trivia of the line before.
    #expect(status.cases.map(\.docComment) == [nil, nil])
  }

  @Test
  func `Reads CRLF line endings, in /// lines and in a block`() throws {
    let source = """
      @ExpoModule
      final class M {
        /// First line.
        /// Second line.
        @JS func lines() {}

        /**
         * First line.
         * Second line.
         */
        @JS func block() {}
      }
      """
    let docs = try functionDocComments(source.replacingOccurrences(of: "\n", with: "\r\n"))
    #expect(docs["lines"] == "First line.\nSecond line.")
    #expect(docs["block"] == "First line.\nSecond line.")
  }

  @Test
  func `Reads the doc comment after a file header and before a declaration's attributes`() throws {
    let visitor = surface(
      """
      // Copyright header.
      //
      // Some license.

      /// The audio module.
      @available(iOS 17.0, *)
      @ExpoModule("Audio")
      public final class AudioModule {}
      """
    )
    #expect(visitor.modules.first?.docComment == "The audio module.")
  }
}

@Suite("Doc comments: declarations")
struct DocCommentDeclarationTests {
  @Test
  func `Reports the doc comment of a module and of its functions, properties and events`() throws {
    let module = try #require(
      surface(
        """
        /// A module.
        @ExpoModule
        final class M {
          /// Loads it.
          @JS(.withAsync("loadAsync"))
          func load() {}

          /// Two bindings.
          @JS var width = 0, height = 0

          /// Fires on change.
          @Event
          var onChange: (Int) -> Void

          #if os(iOS)
            /// Only on iOS.
            @Event
            var onIOSChange: () -> Void
          #endif

          /// Before `#if`, so not the comment of the event in it, as for the compiler.
          #if os(macOS)
            @Event
            var onMacChange: () -> Void
          #endif

          @JS func undocumented() {}
        }
        """
      ).modules.first
    )
    #expect(module.docComment == "A module.")
    // The promise-returning variant of `.withAsync` is the same declaration.
    #expect(module.functions.map(\.jsName) == ["load", "loadAsync", "undocumented"])
    #expect(module.functions.map(\.docComment) == ["Loads it.", "Loads it.", nil])
    // Each binding of one declaration gets its comment, as the compiler gives it.
    #expect(module.properties.map(\.docComment) == ["Two bindings.", "Two bindings."])
    #expect(module.events.map(\.docComment) == ["Fires on change.", "Only on iOS.", nil])
  }

  @Test
  func `Reports the doc comment of shared objects, JavaScript classes and their initializers`() throws {
    let visitor = surface(
      """
      /// A player.
      @SharedObject
      final class Player: SharedObject {
        /// Creates a player.
        @JS init(url: String) {}

        /// Plays it.
        @JS func play() {}

        /// The volume.
        @JS static var volume = 1.0

        /// Fires at the end.
        @Event var onEnd: () -> Void
      }

      /// A shape.
      @JSClass
      final class Shape {
        /// Creates a shape.
        @JS init() {}

        /// The area.
        @JS var area: Double { 0 }
      }
      """
    )
    let player = try #require(visitor.sharedObjects.first)
    #expect(player.docComment == "A player.")
    #expect(player.initializer?.docComment == "Creates a player.")
    #expect(player.functions.map(\.docComment) == ["Plays it."])
    #expect(player.properties.map(\.docComment) == ["The volume."])
    #expect(player.events.map(\.docComment) == ["Fires at the end."])

    let shape = try #require(visitor.classes.first)
    #expect(shape.docComment == "A shape.")
    #expect(shape.initializer?.docComment == "Creates a shape.")
    #expect(shape.properties.map(\.docComment) == ["The area."])
  }

  @Test
  func `Reports the doc comment of records, enums, unions and their members`() throws {
    let visitor = surface(
      """
      /// Options.
      @Record
      struct Options {
        /// The title.
        var title: String = ""
        var count: Int = 0
      }

      /// A status.
      enum Status: String, Enumerable {
        /// Both cases.
        case idle, playing
        /// Paused.
        case paused
      }

      /// A source.
      @Union
      enum Source {
        /// A URL.
        case url(String)
        case options(Options)
      }
      """
    )
    let record = try #require(visitor.records.first)
    #expect(record.docComment == "Options.")
    #expect(record.properties.map(\.docComment) == ["The title.", nil])

    let status = try #require(visitor.enums.first)
    #expect(status.docComment == "A status.")
    #expect(status.cases.map(\.docComment) == ["Both cases.", "Both cases.", "Paused."])

    let source = try #require(visitor.unions.first)
    #expect(source.docComment == "A source.")
    #expect(source.members.map(\.docComment) == ["A URL.", nil])
  }

  @Test
  func `Keeps the doc comments of members that are joined from other declarations`() throws {
    let surface = try scannedSurface([
      "Views.swift": """
      /// Props of every media view.
      @ViewProps
      struct MediaProps {
        /// Whether it's muted.
        var muted = false
        /// Fires on an error.
        var onError: (String) -> Void
      }

      /// A media view.
      @ExpoView<MediaProps>
      final class MediaView: ExpoNativeView {
        /// Seeks to a time.
        @JS func seek(to time: Double) {}

        /// The position.
        @JS var position: Double { 0 }
      }

      /// The state of a field.
      @ViewState
      final class FieldState: ViewState<MediaProps> {
        /// Focuses the field.
        @JS func focus() {}
      }

      /// A field.
      @ExpoView<MediaProps, FieldState>
      struct FieldView: View {
        var body: some View { EmptyView() }
      }
      """,
      "Classes.swift": """
      @SharedObject
      open class Playable: SharedObject {
        /// Stops it.
        @JS func stop() {}
      }

      @SharedObject
      final class Player: Playable {}

      extension Player {
        /// Fires on a tick.
        @Event var onTick: () -> Void
      }
      """,
    ])

    let media = try #require(surface.views.first { $0.name == "MediaView" })
    #expect(media.docComment == "A media view.")
    #expect(media.props?.map(\.docComment) == ["Whether it's muted."])
    #expect(media.events?.map(\.docComment) == ["Fires on an error."])
    #expect(media.functions.map(\.docComment) == ["Seeks to a time."])
    #expect(media.properties.map(\.docComment) == ["The position."])

    // A SwiftUI view gets the members of its state class, with their comments.
    let field = try #require(surface.views.first { $0.name == "FieldView" })
    #expect(field.docComment == "A field.")
    #expect(field.functions.map(\.docComment) == ["Focuses the field."])

    // An inherited member keeps the comment of the superclass that declares it, and an event declared
    // in an extension keeps its own.
    let player = try #require(surface.sharedObjects.first { $0.name == "Player" })
    #expect(player.functions.map(\.inheritedFrom) == ["Playable"])
    #expect(player.functions.map(\.docComment) == ["Stops it."])
    #expect(player.events.map(\.docComment) == ["Fires on a tick."])
  }

  @Test
  func `Encodes the doc comment, and leaves the field out when there is none`() throws {
    let module = try #require(
      surface(
        """
        @ExpoModule
        final class M {
          /// Documented.
          @JS func documented() {}

          @JS func undocumented() {}
        }
        """
      ).modules.first
    )
    let data = try JSONEncoder().encode(module.functions)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    #expect(json.map { $0["docComment"] as? String } == ["Documented.", nil])
    #expect(json.map { $0.keys.contains("docComment") } == [true, false])
  }

  @Test
  func `Encodes the doc comment of every kind of declaration and member`() throws {
    let surface = try scannedSurface([
      "Source.swift": """
      /// Doc.
      @ExpoModule
      final class M {
        /// Doc.
        @JS func f() {}
        /// Doc.
        @JS var p = 0
        /// Doc.
        @Event var onChange: () -> Void
      }

      /// Doc.
      @SharedObject
      final class S: SharedObject {
        /// Doc.
        @JS init() {}
        /// Doc.
        @JS func f() {}
        /// Doc.
        @JS var p = 0
        /// Doc.
        @Event var onChange: () -> Void
      }

      /// Doc.
      @JSClass
      final class C {
        /// Doc.
        @JS init() {}
      }

      /// Doc.
      @Record
      struct R {
        /// Doc.
        var x: Int = 0
      }

      /// Doc.
      enum E: String, Enumerable {
        /// Doc.
        case a
      }

      /// Doc.
      @Union
      enum U {
        /// Doc.
        case text(String)
      }

      @ViewProps
      struct P {
        /// Doc.
        var title: String = ""
        /// Doc.
        var onTap: () -> Void
      }

      /// Doc.
      @ExpoView<P>
      final class V: ExpoNativeView {
        /// Doc.
        @JS func f() {}
        /// Doc.
        @JS var p: Int { 0 }
      }
      """
    ])

    // Every declaration and member has `platforms`, so each object with it must have the comment.
    var objects: [[String: Any]] = []
    func collect(_ value: Any) {
      if let object = value as? [String: Any] {
        if object["platforms"] != nil {
          objects.append(object)
        }
        object.values.forEach(collect)
      } else if let array = value as? [Any] {
        array.forEach(collect)
      }
    }
    collect(try JSONSerialization.jsonObject(with: JSONEncoder().encode(surface)))

    // The module and 3 members, the shared object and 4, the class and 1, the record and 1, the enum and
    // 1, the union and 1, and the view with 2 members, 1 prop and 1 event.
    #expect(objects.count == 22)
    #expect(objects.allSatisfy { $0["docComment"] as? String == "Doc." })
  }
}
