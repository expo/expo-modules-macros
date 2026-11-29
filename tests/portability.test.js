'use strict';

const assert = require('node:assert/strict');
const { describe, it } = require('node:test');

const { checkPortabilitySource } = require('../scripts/check-portability');

describe('FoundationEssentials portability linter', () => {
  it('allows guarded Foundation imports and Apple-only fallbacks', () => {
    const source = `
#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

#if canImport(FoundationEssentials)
func walk() {}
#else
func walk(fm: FileManager, url: URL) {
  _ = fm.enumerator(at: url, includingPropertiesForKeys: nil)
}
#endif
`;
    assert.deepEqual(checkPortabilitySource(source, 'Test.swift'), []);
  });

  it('allows !canImport(FoundationEssentials) blocks', () => {
    const source = `
#if !canImport(FoundationEssentials)
import Foundation
let set = CharacterSet.whitespaces
#endif
`;
    assert.deepEqual(checkPortabilitySource(source, 'Test.swift'), []);
  });

  it('ignores comments mentioning forbidden APIs', () => {
    const source = `
// Don't use FileHandle, NSRegularExpression, CharacterSet, NSString, or .enumerator(
/* Nested /* FileHandle */ NSString */
let ok = 1
`;
    assert.deepEqual(checkPortabilitySource(source, 'Test.swift'), []);
  });

  it('reports unguarded Foundation imports and Foundation-only APIs', () => {
    const source = `
import Foundation
let a = FileHandle.standardOutput
let b = try NSRegularExpression(pattern: "a")
let c = CharacterSet.alphanumerics
let d = ("x" as NSString).lastPathComponent
let e = FileManager.default.enumerator(atPath: ".")
`;
    const findings = checkPortabilitySource(source, 'Bad.swift');
    assert.equal(findings.length, 6);
    assert.deepEqual(
      findings.map((f) => f.line),
      [2, 3, 4, 5, 6, 7]
    );
  });

  it('reports forbidden APIs inside the FoundationEssentials branch of #if canImport(FoundationEssentials)', () => {
    const source = `
#if canImport(FoundationEssentials)
let handle = FileHandle.standardError
#else
let handle = FileHandle.standardError
#endif
`;
    const findings = checkPortabilitySource(source, 'Branch.swift');
    assert.equal(findings.length, 1);
    assert.equal(findings[0].line, 3);
  });
});
