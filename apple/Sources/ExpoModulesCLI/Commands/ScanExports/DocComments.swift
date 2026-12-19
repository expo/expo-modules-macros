import SwiftSyntax

/// The documentation comment of a declaration, read as the compiler reads it for Quick Help and DocC:
/// the `///` and `/** */` comments in the leading trivia of the declaration's first token. So a doc
/// comment written after the attributes or the modifiers doesn't count, and one written before `#if` doesn't
/// belong to a declaration in its clauses. A declaration that introduces several cases or bindings
/// (`case a, b`, `var x, y: Int`) gives each of them its comment.
///
/// One case differs from the compiler: a `///` comment at the end of a line of code, such as
/// `case idle /// Nothing plays.`, is in the trailing trivia of that line, so no declaration gets it.
/// The compiler gives it to the next declaration.
///
/// A doc comment that a blank line separates from the comment before it, of any kind, starts a new
/// group, and only the last group counts. So a `//` comment between two doc comments keeps them in one
/// group, and a blank line or a `//` comment between the group and the declaration doesn't detach it.
///
/// The text comes without the comment markers, without the ` * ` decoration of the lines of a block
/// comment, without the indentation that its lines share, and without trailing whitespace, with the
/// lines joined by `\n`. `nil` when there is no doc comment or it holds only whitespace.
func docComment(of node: some SyntaxProtocol) -> String? {
  return docComment(in: node.leadingTrivia)
}

/// The documentation comment in a trivia, as `docComment(of:)` describes it.
func docComment(in trivia: Trivia) -> String? {
  var group: [TriviaPiece] = []
  // The newlines since the last comment, so more than one is a blank line.
  var newlines = 0

  for piece in trivia {
    switch piece {
    case .docLineComment, .docBlockComment:
      if newlines > 1 {
        group = []
      }
      group.append(piece)
      newlines = 0
    case .newlines(let count), .carriageReturns(let count), .carriageReturnLineFeeds(let count):
      newlines += count
    case .spaces, .tabs, .verticalTabs, .formfeeds:
      // Whitespace within a line, so a line of spaces is a blank line too.
      break
    default:
      // A `//` or `/* */` comment, or text that the parser didn't expect.
      newlines = 0
    }
  }

  var lines: [Substring] = []
  var lineComments: [Substring] = []
  for piece in group {
    switch piece {
    case .docLineComment(let text):
      lineComments.append(Substring(text).droppingPrefix("///"))
    case .docBlockComment(let text):
      lines += removingCommonIndentation(lineComments)
      lineComments = []
      lines += blockCommentLines(text)
    default:
      break
    }
  }
  lines += removingCommonIndentation(lineComments)

  let trimmed = lines.map { $0.droppingTrailingWhitespace() }
  guard let first = trimmed.firstIndex(where: { !$0.isEmpty }),
    let last = trimmed.lastIndex(where: { !$0.isEmpty })
  else {
    return nil
  }
  return trimmed[first...last].joined(separator: "\n")
}

/// The lines of a `/** */` comment without its markers. The first line starts after `/**`, so it is
/// read without its leading whitespace. The other lines lose the ` * ` decoration when each of them that
/// isn't blank has it (see `isDecorationLine(_:)`), then the indentation that they share. That
/// indentation is counted without the first line, so when the first line has text and every other line
/// is indented more, such as a code block, the extra indentation is removed too.
private func blockCommentLines(_ text: String) -> [Substring] {
  var body = Substring(text).droppingPrefix("/**")
  if body.hasSuffix("*/") {
    body = body.dropLast(2)
  }
  let lines = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
  guard let firstLine = lines.first else {
    return []
  }
  var rest = Array(lines.dropFirst())
  let isDecorated = rest.allSatisfy { isBlank($0) || isDecorationLine($0) }
  if isDecorated {
    rest = rest.map { line in
      guard !isBlank(line) else {
        return line
      }
      return line.drop(while: isIndentation).dropFirst().droppingPrefix(" ")
    }
  }
  return [firstLine.drop(while: isIndentation)] + removingCommonIndentation(rest)
}

/// True when a line of a block comment starts with the `*` decoration: a `*` after the indentation,
/// followed by whitespace or the end of the line. So a line that starts with Markdown, such as
/// `**Bold**` or `*emphasis*`, doesn't have it, as for the compiler.
private func isDecorationLine(_ line: Substring) -> Bool {
  let text = line.drop(while: isIndentation)
  guard text.first == "*" else {
    return false
  }
  return text.dropFirst().first.map(\.isWhitespace) ?? true
}

/// The lines without the leading whitespace that all of them that aren't blank share.
private func removingCommonIndentation(_ lines: [Substring]) -> [Substring] {
  let indentation =
    lines
    .filter { !isBlank($0) }
    .map { $0.prefix(while: isIndentation).count }
    .min() ?? 0
  return lines.map { isBlank($0) ? "" : $0.dropFirst(indentation) }
}

private func isIndentation(_ character: Character) -> Bool {
  return character == " " || character == "\t"
}

private func isBlank(_ line: Substring) -> Bool {
  return line.allSatisfy(\.isWhitespace)
}

extension Substring {
  fileprivate func droppingPrefix(_ prefix: String) -> Substring {
    return hasPrefix(prefix) ? dropFirst(prefix.count) : self
  }

  fileprivate func droppingTrailingWhitespace() -> Substring {
    var end = endIndex
    while end > startIndex, self[index(before: end)].isWhitespace {
      end = index(before: end)
    }
    return self[startIndex..<end]
  }
}
