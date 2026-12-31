'use strict';

// @ref LLP 0002#mirrored-declarations [tests] -- Checks the table of that section against the sources

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { describe, it } = require('node:test');

const repoRoot = path.resolve(__dirname, '..');
const documentPath = path.join(repoRoot, 'llp', '0002-macro-and-scanner-parity.spec.md');
const macroRoot = path.join(repoRoot, 'apple', 'Sources', 'ExpoModulesMacrosCore');
const scannerRoot = path.join(repoRoot, 'apple', 'Sources', 'ExpoModulesCLI');

const sectionHeading = '## Mirrored declarations';

// The comment that a macro declaration in the table has above it. Built from two parts, so that
// `scripts/ref-check` doesn't read this line as a reference.
const referenceMarker = '@' + 'ref LLP 0002#mirrored-declarations';

// The keywords of the declarations that the table can name. A function or a type comes before a
// property of the same name, see `declarationLines`.
const typeAndFunctionKeywords = ['func', 'enum', 'struct', 'class', 'actor', 'protocol', 'typealias', 'extension'];
const propertyKeywords = ['var', 'let'];
const declarationKeywords = [...typeAndFunctionKeywords, ...propertyKeywords].join('|');
// The name can't be a keyword itself, so that `class func name` gives `name` and not `func`.
const declarationPattern = new RegExp(`\\b(${declarationKeywords})\\s+(?!(?:${declarationKeywords})\\b)(\\w+)`, 'g');

/**
 * The rows of the first table below `heading` in a Markdown document, each as the texts of its
 * cells, without the header row and the separator row. Empty when the document has no such table.
 */
function tableRows(markdown, heading) {
  const lines = markdown.split(/\r?\n/);
  const start = lines.indexOf(heading);
  if (start === -1) {
    return [];
  }
  const rows = [];
  for (const line of lines.slice(start + 1)) {
    if (line.startsWith('|')) {
      rows.push(
        line
          .split('|')
          .slice(1, -1)
          .map((cell) => cell.trim())
      );
    } else if (rows.length > 0 || line.startsWith('#')) {
      break;
    }
  }
  return rows.slice(2);
}

/** The texts in backticks in a table cell: "`a`, `b`" gives `['a', 'b']`. */
function codeSpans(cell) {
  return [...cell.matchAll(/`([^`]+)`/g)].map((match) => match[1]);
}

/**
 * The lines of a Swift source, each with its kind: `'comment'` for a line that starts in or with a
 * comment, `'string'` for a line that starts inside a multi-line string literal, and `'code'` for
 * the other lines.
 *
 * It reads the delimiters line by line and doesn't parse Swift. So it doesn't see a block comment
 * that starts after code on a line, and it takes `"""` in a single-line string for a delimiter. A
 * comment after code on a line and a single-line string literal are part of a `'code'` line, so a
 * declaration that only such a text holds counts as a declaration.
 */
function swiftLines(source) {
  const count = (text, pattern) => (text.match(pattern) ?? []).length;
  let commentDepth = 0;
  let inString = false;
  return source.split(/\r?\n/).map((text) => {
    const trimmed = text.trim();
    let kind = 'code';
    if (inString) {
      kind = 'string';
      inString = count(trimmed, /"""/g) % 2 === 0;
    } else if (commentDepth > 0 || trimmed.startsWith('/*')) {
      kind = 'comment';
      commentDepth = Math.max(0, commentDepth + count(trimmed, /\/\*/g) - count(trimmed, /\*\//g));
    } else if (trimmed.startsWith('//')) {
      kind = 'comment';
    } else {
      inString = count(trimmed, /"""/g) % 2 === 1;
    }
    return { text, trimmed, kind };
  });
}

/** The declarations on a line of code, as `{ keyword, name }`. */
function declarationsOn(line) {
  if (line.kind !== 'code') {
    return [];
  }
  return [...line.trimmed.matchAll(declarationPattern)].map((match) => ({ keyword: match[1], name: match[2] }));
}

/**
 * The indexes of the lines that declare `name`. When a function or a type has the name, only those
 * lines count, and not a property or a local constant of the same name
 * (`let isStored = isStored(binding)`).
 */
function declarationLines(lines, name) {
  const found = { first: [], second: [] };
  lines.forEach((line, index) => {
    for (const declaration of declarationsOn(line)) {
      if (declaration.name === name) {
        found[propertyKeywords.includes(declaration.keyword) ? 'second' : 'first'].push(index);
      }
    }
  });
  return found.first.length > 0 ? found.first : found.second;
}

/** True when a line holds only attributes, such as `@MainActor`, and no declaration. */
function isAttributeLine(line) {
  return line.kind === 'code' && line.trimmed.startsWith('@') && declarationsOn(line).length === 0;
}

/** True when the comment and attribute lines directly above line `index` hold the reference. */
function hasReferenceAbove(lines, index) {
  for (let i = index - 1; i >= 0; i--) {
    if (lines[i].kind === 'comment') {
      if (lines[i].trimmed.includes(referenceMarker)) {
        return true;
      }
    } else if (!isAttributeLine(lines[i])) {
      return false;
    }
  }
  return false;
}

/**
 * The name that the first line of code below line `index` declares, after the comment and attribute
 * lines, or `null` when that line declares no name that the table can hold.
 */
function declaredNameBelow(lines, index) {
  for (let i = index + 1; i < lines.length; i++) {
    if (lines[i].kind === 'comment' || isAttributeLine(lines[i])) {
      continue;
    }
    const [declaration] = declarationsOn(lines[i]);
    return declaration ? declaration.name : null;
  }
  return null;
}

/**
 * Checks the table of mirrored declarations in `markdown` against the Swift sources, and returns
 * the problems as texts. `macroSources` and `scannerSources` map the path of each file, from the
 * root of its target and with `/` separators, to its text.
 *
 * - Each name in the table must be an identifier that the file of its row declares.
 * - Each macro declaration in the table must have the reference above it.
 * - Each reference in the macro sources must be above a declaration that the table lists.
 */
function checkMirroredDeclarations(markdown, macroSources, scannerSources) {
  const rows = tableRows(markdown, sectionHeading);
  if (rows.length === 0) {
    return [`no table found below "${sectionHeading}"`];
  }

  const problems = [];
  // The macro declarations that the table lists, as `<file>#<name>`.
  const listed = new Set();
  const parsed = new Map();
  const linesOf = (sources, file) => {
    if (!parsed.has(sources)) {
      parsed.set(sources, new Map());
    }
    const files = parsed.get(sources);
    if (!files.has(file)) {
      files.set(file, swiftLines(sources.get(file)));
    }
    return files.get(file);
  };

  rows.forEach((cells, rowIndex) => {
    const row = `row ${rowIndex + 1}`;
    if (cells.length !== 4) {
      problems.push(`${row} has ${cells.length} cells, not 4`);
      return;
    }
    const sides = [
      { label: 'macro', names: cells[0], files: cells[1], sources: macroSources },
      { label: 'scanner', names: cells[2], files: cells[3], sources: scannerSources },
    ];
    for (const side of sides) {
      const names = codeSpans(side.names);
      const files = codeSpans(side.files);
      if (names.length === 0 || files.length !== 1) {
        problems.push(`${row} needs ${side.label} names and one ${side.label} file in backticks`);
        continue;
      }
      const [file] = files;
      if (!side.sources.has(file)) {
        problems.push(`${row}: no ${side.label} file ${file}`);
        continue;
      }
      const lines = linesOf(side.sources, file);
      for (const name of names) {
        if (!/^\w+$/.test(name)) {
          problems.push(`${row}: ${name} is not a name without argument labels`);
          continue;
        }
        const indexes = declarationLines(lines, name);
        if (indexes.length === 0) {
          problems.push(`${row}: ${file} doesn't declare ${name}`);
        } else if (side.label === 'macro') {
          listed.add(`${file}#${name}`);
          if (!indexes.some((index) => hasReferenceAbove(lines, index))) {
            problems.push(`${file}: ${name} has no "${referenceMarker}" comment above it`);
          }
        }
      }
    }
  });

  for (const file of macroSources.keys()) {
    const lines = linesOf(macroSources, file);
    lines.forEach((line, index) => {
      if (line.kind !== 'comment' || !line.trimmed.includes(referenceMarker)) {
        return;
      }
      const name = declaredNameBelow(lines, index);
      if (name === null) {
        problems.push(`${file}:${index + 1}: the reference is not above a function, a property or a type`);
      } else if (!listed.has(`${file}#${name}`)) {
        problems.push(`${file}:${index + 1}: the table doesn't list ${name}`);
      }
    });
  }

  return problems;
}

/** The text of each `.swift` file below `root`, by its path from `root` with `/` separators. */
function swiftSources(root) {
  const sources = new Map();
  for (const entry of fs.readdirSync(root, { recursive: true })) {
    if (entry.endsWith('.swift')) {
      sources.set(entry.split(path.sep).join('/'), fs.readFileSync(path.join(root, entry), 'utf8'));
    }
  }
  return sources;
}

describe('Mirrored declarations of LLP 0002', () => {
  const table = (rows) =>
    [
      sectionHeading,
      '',
      '| Macro declaration | Macro file | Scanner declaration | Scanner file |',
      '| --- | --- | --- | --- |',
      ...rows,
      '',
    ].join('\n');
  const reference = `// ${referenceMarker} -- The scanner has a copy`;
  const row = '| `isStored`, `Kind` | `Support/Helpers.swift` | `isStoredBinding` | `Commands/Visitor.swift` |';
  const macroSource = [
    reference,
    '/// True for a stored property.',
    'internal func isStored(_ binding: Binding) -> Bool {',
    '  let isStored = true',
    '  return isStored',
    '}',
    '',
    reference,
    '@frozen',
    'internal enum Kind {}',
  ].join('\n');
  const macro = (source) => new Map([['Support/Helpers.swift', source]]);
  const scanner = (source) => new Map([['Commands/Visitor.swift', source]]);
  const macroSources = macro(macroSource);
  const scannerSources = scanner('private func isStoredBinding() -> Bool { true }');
  const check = (rows, macros = macroSources, scanners = scannerSources) =>
    checkMirroredDeclarations(table(rows), macros, scanners);

  it('matches the sources of this repository', () => {
    const markdown = fs.readFileSync(documentPath, 'utf8');
    assert.deepEqual(checkMirroredDeclarations(markdown, swiftSources(macroRoot), swiftSources(scannerRoot)), []);
  });

  it('accepts a table that matches the sources', () => {
    assert.deepEqual(check([row]), []);
  });

  it('accepts CRLF line endings', () => {
    const crlf = (text) => text.replace(/\n/g, '\r\n');
    const scanners = scanner(crlf('private func isStoredBinding() -> Bool { true }\n'));
    assert.deepEqual(checkMirroredDeclarations(crlf(table([row])), macro(crlf(macroSource)), scanners), []);
  });

  it('accepts an attribute on the line of the declaration, and a block comment above it', () => {
    const source = [
      reference,
      '@inlinable internal func isStored() -> Bool { true }',
      '',
      reference,
      '/**',
      ' A kind.',
      ' */',
      'internal enum Kind {}',
    ].join('\n');
    assert.deepEqual(check([row], macro(source)), []);
  });

  it('accepts a reference above an extension that the table names, and above a class function', () => {
    const source = `${reference}\nextension Kind {}\n\n${reference}\nclass func isStored() {}`;
    assert.deepEqual(check([row], macro(source)), []);
  });

  it('reports a document without the table', () => {
    const problems = [`no table found below "${sectionHeading}"`];
    assert.deepEqual(checkMirroredDeclarations('# Title\n', macroSources, scannerSources), problems);
    assert.deepEqual(check([]), problems);
  });

  it('reports a name that its file does not declare, and a file that does not exist', () => {
    const renamed = scanner('// func isStoredBinding was here\nprivate func isStored() {}');
    assert.deepEqual(check([row], macroSources, renamed), [
      "row 1: Commands/Visitor.swift doesn't declare isStoredBinding",
    ]);
    assert.deepEqual(check([row], macroSources, new Map()), ['row 1: no scanner file Commands/Visitor.swift']);
  });

  it('reports a name that only a string literal or a block comment declares', () => {
    const inString = scanner('let template = """\n  func isStoredBinding() {}\n  """\nfunc other() {}');
    const inComment = scanner('/*\n func isStoredBinding() {}\n*/\nfunc other() {}');
    const problems = ["row 1: Commands/Visitor.swift doesn't declare isStoredBinding"];
    assert.deepEqual(check([row], macroSources, inString), problems);
    assert.deepEqual(check([row], macroSources, inComment), problems);
  });

  it('reports a name with argument labels', () => {
    const labeled = row.replace('`isStored`', '`isStored(_:)`');
    assert.deepEqual(check([labeled]), [
      'row 1: isStored(_:) is not a name without argument labels',
      "Support/Helpers.swift:1: the table doesn't list isStored",
    ]);
  });

  it('reports a macro declaration without the reference above it', () => {
    const source = macroSource.replace(`${reference}\n@frozen`, '@frozen');
    assert.deepEqual(check([row], macro(source)), [
      `Support/Helpers.swift: Kind has no "${referenceMarker}" comment above it`,
    ]);
  });

  it('reports a reference that is above a local constant with the name of a function', () => {
    const source = [
      '/// True for a stored property.',
      'internal func isStored(_ binding: Binding) -> Bool {',
      `  ${reference}`,
      '  let isStored = true',
      '  return isStored',
      '}',
      '',
      reference,
      'internal enum Kind {}',
    ].join('\n');
    assert.deepEqual(check([row], macro(source)), [
      `Support/Helpers.swift: isStored has no "${referenceMarker}" comment above it`,
    ]);
  });

  it('reports a reference above a declaration that the table does not list', () => {
    const source = [
      macroSource,
      `${reference}\nprivate func unlisted() {}`,
      `${reference}\ninit() {}`,
      `${reference}\n`,
    ].join('\n\n');
    assert.deepEqual(check([row], macro(source)), [
      "Support/Helpers.swift:12: the table doesn't list unlisted",
      'Support/Helpers.swift:15: the reference is not above a function, a property or a type',
      'Support/Helpers.swift:18: the reference is not above a function, a property or a type',
    ]);
  });

  it('reports a row with the wrong shape', () => {
    const noSources = new Map();
    assert.deepEqual(check(['| `a` | `A.swift` | `b` |'], noSources, noSources), ['row 1 has 3 cells, not 4']);
    const unquoted = '| isStored | `Support/Helpers.swift` | `isStoredBinding` | Visitor.swift |';
    assert.deepEqual(check([unquoted], noSources, noSources), [
      'row 1 needs macro names and one macro file in backticks',
      'row 1 needs scanner names and one scanner file in backticks',
    ]);
  });
});
