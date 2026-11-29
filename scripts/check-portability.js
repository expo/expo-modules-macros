#!/usr/bin/env node
'use strict';

// Static linter enforcing cross-platform Swift portability rules in `apple/Sources/`:
// 1. Every `import Foundation` must be inside an `#else` branch of
//    `#if canImport(FoundationEssentials)` (or `#if !canImport(FoundationEssentials)`).
// 2. Foundation-only APIs (`FileHandle`, `NSRegularExpression`, `CharacterSet`, `NSString`,
//    and `FileManager.enumerator` / `.enumerator(`) may not be used outside an Apple-only
//    `Foundation` fallback branch.
//
// Usage: node scripts/check-portability.js [path ...]

const childProcess = require('node:child_process');
const fs = require('node:fs');

const FORBIDDEN_APIS = [
  {
    name: 'FileHandle',
    pattern: /\bFileHandle\b/,
    hint: 'Use Core/StandardStreams.swift or Data/URL APIs from FoundationEssentials.',
  },
  {
    name: 'NSRegularExpression',
    pattern: /\bNSRegularExpression\b/,
    hint: 'Use Swift Regex or plain UTF-8 scanning instead of NSRegularExpression.',
  },
  {
    name: 'CharacterSet',
    pattern: /\bCharacterSet\b/,
    hint: 'Use Swift Character/UnicodeScalar predicates instead of CharacterSet.',
  },
  {
    name: 'NSString',
    pattern: /\bNSString\b/,
    hint: 'Use Swift String and URL APIs instead of NSString path methods.',
  },
  {
    name: 'FileManager.enumerator',
    pattern: /\.enumerator\s*\(/,
    hint: 'Guard FileManager.enumerator behind `#if canImport(FoundationEssentials) ... #else ... #endif`.',
  },
];

const IMPORT_FOUNDATION_PATTERN =
  /^\s*(?:(?:public|internal|private|fileprivate|package)\s+)?(?:@_exported\s+)?import\s+Foundation\b/;

/**
 * Strips `//` line comments and nested `/* ... *\/` block comments from Swift source while
 * preserving newlines so line numbers stay unchanged.
 */
function stripCommentsPreservingLines(source) {
  let out = '';
  let i = 0;
  while (i < source.length) {
    const ch = source[i];
    const next = source[i + 1];
    if (ch === '/' && next === '/') {
      i += 2;
      while (i < source.length && source[i] !== '\n' && source[i] !== '\r') {
        i += 1;
      }
      continue;
    }
    if (ch === '/' && next === '*') {
      let depth = 1;
      i += 2;
      while (i < source.length && depth > 0) {
        if (source[i] === '/' && source[i + 1] === '*') {
          depth += 1;
          i += 2;
        } else if (source[i] === '*' && source[i + 1] === '/') {
          depth -= 1;
          i += 2;
        } else {
          if (source[i] === '\n') {
            out += '\n';
          }
          i += 1;
        }
      }
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

/**
 * Checks a single Swift source string and returns an array of `{ file, line, message }` findings.
 */
function checkPortabilitySource(source, file) {
  const findings = [];
  const lines = stripCommentsPreservingLines(source).split(/\r?\n/);
  // Each frame tracks whether an enclosing `#if` is a `canImport(FoundationEssentials)` guard
  // and whether we are currently inside its `#else` branch.
  const stack = [];

  const inFoundationFallback = () =>
    stack.some(
      (frame) =>
        (frame.kind === 'canImportEssentials' && frame.inElse) ||
        (frame.kind === 'cannotImportEssentials' && !frame.inElse)
    );

  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index];
    const lineNumber = index + 1;
    const trimmed = line.trim();

    if (/^#if\b/.test(trimmed)) {
      const condition = trimmed.slice(3).trim();
      let kind = 'other';
      if (/^canImport\s*\(\s*FoundationEssentials\s*\)$/.test(condition)) {
        kind = 'canImportEssentials';
      } else if (/^!\s*canImport\s*\(\s*FoundationEssentials\s*\)$/.test(condition)) {
        kind = 'cannotImportEssentials';
      }
      stack.push({ kind, inElse: false });
      continue;
    }
    if (/^#elseif\b/.test(trimmed)) {
      if (stack.length > 0) {
        stack[stack.length - 1] = { kind: 'other', inElse: false };
      }
      continue;
    }
    if (/^#else\b/.test(trimmed)) {
      if (stack.length > 0) {
        stack[stack.length - 1].inElse = true;
      }
      continue;
    }
    if (/^#endif\b/.test(trimmed)) {
      if (stack.length > 0) {
        stack.pop();
      }
      continue;
    }

    if (inFoundationFallback()) {
      continue;
    }

    if (IMPORT_FOUNDATION_PATTERN.test(line)) {
      findings.push({
        file,
        line: lineNumber,
        message:
          "unguarded 'import Foundation' breaks static Windows/Linux builds; guard with '#if canImport(FoundationEssentials) ... #else import Foundation #endif'",
      });
    }

    for (const api of FORBIDDEN_APIS) {
      if (api.pattern.test(line)) {
        findings.push({
          file,
          line: lineNumber,
          message: `Foundation-only API '${api.name}' is unavailable under FoundationEssentials. ${api.hint}`,
        });
      }
    }
  }

  return findings;
}

function listSwiftSources(paths) {
  const result = childProcess.spawnSync(
    'git',
    ['ls-files', '-z', '--cached', '--others', '--exclude-standard', '--', ...paths],
    { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }
  );
  if (result.error) {
    throw result.error;
  }
  if (result.status !== 0) {
    throw new Error(`git ls-files exited with code ${result.status}:\n${result.stderr}`);
  }
  return [...new Set(result.stdout.split('\0'))].filter(
    (file) => file.endsWith('.swift') && fs.existsSync(file)
  );
}

function main() {
  const args = process.argv.slice(2);
  const paths = args.length > 0 ? args : ['apple/Sources'];
  const files = listSwiftSources(paths);
  let findingsCount = 0;

  for (const file of files) {
    const source = fs.readFileSync(file, 'utf8');
    const findings = checkPortabilitySource(source, file);
    for (const finding of findings) {
      console.error(`${finding.file}:${finding.line}: error: ${finding.message}`);
      findingsCount += 1;
    }
  }

  if (findingsCount > 0) {
    console.error(`Found ${findingsCount} FoundationEssentials portability issue${findingsCount === 1 ? '' : 's'}.`);
    return 1;
  }
  return 0;
}

module.exports = { checkPortabilitySource };

if (require.main === module) {
  try {
    process.exitCode = main();
  } catch (error) {
    console.error(error);
    process.exitCode = 1;
  }
}
