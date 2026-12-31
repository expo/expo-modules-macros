'use strict';

// Checks the links that `scripts/ref-check` doesn't read, in the documents in `llp/`, in `AGENTS.md`
// and in `README.md`: the relative Markdown links, and each "LLP NNNN" and "LLP NNNN#anchor" text.

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { describe, it } = require('node:test');

const repoRoot = path.resolve(__dirname, '..');
const llpRoot = path.join(repoRoot, 'llp');

/**
 * The anchor that a Markdown heading gets: lower case, without backticks and punctuation, and with
 * a hyphen for each space. `scripts/ref-check` uses the same rule for the anchor of a reference.
 */
function headingAnchor(heading) {
  return [...heading.replace(/`/g, '').trim().toLowerCase()]
    .map((character) => (character === ' ' || character === '\t' ? '-' : character))
    .filter((character) => /[\p{L}\p{N}_-]/u.test(character))
    .join('');
}

/**
 * The lines of a Markdown document, each as `{ text, number, inCodeBlock }`. The number counts from
 * 1. `inCodeBlock` is true for the lines of a fenced code block, with its two fence lines.
 */
function markdownLines(markdown) {
  let inCodeBlock = false;
  return markdown.split(/\r?\n/).map((text, index) => {
    const isFence = text.trimStart().startsWith('```');
    const line = { text, number: index + 1, inCodeBlock: inCodeBlock || isFence };
    if (isFence) {
      inCodeBlock = !inCodeBlock;
    }
    return line;
  });
}

/** The anchors of the headings in a Markdown document, without the headings in code blocks. */
function headingAnchors(markdown) {
  const anchors = new Set();
  for (const line of markdownLines(markdown)) {
    const match = line.inCodeBlock ? null : line.text.match(/^#{1,6}\s+(.+?)\s*$/);
    if (match) {
      anchors.add(headingAnchor(match[1]));
    }
  }
  return anchors;
}

/**
 * Checks the "LLP NNNN" and "LLP NNNN#anchor" texts in `markdown`, the text of the file `file`, and
 * returns the problems as texts. The number must be the number of a document, and the anchor a
 * heading of that document. `files` maps the path of each Markdown file, from the root of the
 * repository and with `/` separators, to its text. `documents` maps the number of each LLP document
 * to its path.
 *
 * The texts in code blocks and in code spans are checked too, so an example must name a document
 * and a heading that exist, or use letters for the number, as in "LLP NNNN".
 */
function checkDocumentNames(file, markdown, files, documents) {
  const problems = [];
  for (const line of markdownLines(markdown)) {
    for (const [text, number, anchor] of line.text.matchAll(/\bLLP (\d{4}(?:\.\d{3})*)(?:#([\w-]+))?/g)) {
      if (!documents.has(number)) {
        problems.push(`${file}:${line.number}: ${text}: no document has the number ${number}`);
      } else if (anchor && !headingAnchors(files.get(documents.get(number))).has(anchor)) {
        problems.push(`${file}:${line.number}: ${text}: ${documents.get(number)} has no heading for #${anchor}`);
      }
    }
  }
  return problems;
}

/**
 * Checks the relative Markdown links in `markdown`, the text of the file `file`, and returns the
 * problems as texts. A link must name a file in `files`, and its anchor a heading of that file. A
 * link without a file part names a heading of `file`. A link can also name a file that isn't in
 * `files`, when `fileExists` returns true for its path. The anchor of such a link is not checked. A
 * link with a scheme, such as `https:`, is not checked.
 *
 * The text in code blocks and in code spans is not read, because code such as `handlers[name](event)`
 * has the shape of a link.
 */
function checkRelativeLinks(file, markdown, files, fileExists = () => false) {
  const problems = [];
  for (const line of markdownLines(markdown)) {
    const prose = line.inCodeBlock ? '' : line.text.replace(/`[^`]*`/g, '');
    for (const [text, link] of prose.matchAll(/\]\(([^)\s]*)\)/g)) {
      if (/^[a-z][a-z0-9+.-]*:/i.test(link)) {
        continue;
      }
      const [linkPath, anchor] = link.split('#');
      const directory = path.posix.dirname(file);
      const target = linkPath === '' ? file : path.posix.normalize(path.posix.join(directory, linkPath));
      if (!files.has(target)) {
        if (!fileExists(target)) {
          problems.push(`${file}:${line.number}: ${text}: no file ${target}`);
        }
      } else if (anchor && !headingAnchors(files.get(target)).has(anchor)) {
        problems.push(`${file}:${line.number}: ${text}: ${target} has no heading for #${anchor}`);
      }
    }
  }
  return problems;
}

describe('Links to the LLP documents', () => {
  const files = new Map([
    ['AGENTS.md', 'Read LLP 0001#macro-lookup first. LLP 0001 has more.'],
    [
      'llp/0001-layout.decision.md',
      '# LLP 0001: Layout\n\n## Macro `lookup`\n\nSee [the README](../README.md#swift-packages).',
    ],
    ['README.md', '# Title\n\n```sh\n# Not a heading\n```\n\n## Swift packages\n'],
  ]);
  const documents = new Map([['0001', 'llp/0001-layout.decision.md']]);
  const names = (file, markdown) => checkDocumentNames(file, markdown, files, documents);
  const links = (file, markdown) => checkRelativeLinks(file, markdown, files);

  it('accepts the links of this repository', () => {
    const repoFiles = new Map();
    const repoDocuments = new Map();
    for (const name of ['AGENTS.md', 'README.md']) {
      repoFiles.set(name, fs.readFileSync(path.join(repoRoot, name), 'utf8'));
    }
    for (const name of fs.readdirSync(llpRoot)) {
      const match = name.match(/^(\d{4}(?:\.\d{3})*)-.+\.md$/);
      if (match) {
        repoFiles.set(`llp/${name}`, fs.readFileSync(path.join(llpRoot, name), 'utf8'));
        repoDocuments.set(match[1], `llp/${name}`);
      }
    }
    assert.ok(repoDocuments.size > 0);
    const fileExists = (file) => fs.existsSync(path.join(repoRoot, file));
    const problems = [];
    for (const [file, markdown] of repoFiles) {
      problems.push(...checkDocumentNames(file, markdown, repoFiles, repoDocuments));
      problems.push(...checkRelativeLinks(file, markdown, repoFiles, fileExists));
    }
    assert.deepEqual(problems, []);
  });

  it('accepts a document number, an anchor, and a relative link that resolve', () => {
    assert.deepEqual(names('AGENTS.md', files.get('AGENTS.md')), []);
    assert.deepEqual(links('llp/0001-layout.decision.md', files.get('llp/0001-layout.decision.md')), []);
    assert.deepEqual(links('llp/0001-layout.decision.md', '[here](#macro-lookup) and [site](https://expo.dev/#x)'), []);
  });

  it('reports a number without a document, and an anchor without a heading', () => {
    assert.deepEqual(names('AGENTS.md', 'LLP 0002 and\n`LLP 0001#not-a-heading`'), [
      'AGENTS.md:1: LLP 0002: no document has the number 0002',
      'AGENTS.md:2: LLP 0001#not-a-heading: llp/0001-layout.decision.md has no heading for #not-a-heading',
    ]);
  });

  it('reports a relative link without a file, and a link anchor without a heading', () => {
    const markdown = '[a](./0002-missing.spec.md) [b](../README.md#swift)\n\n[c](#missing)';
    assert.deepEqual(links('llp/0001-layout.decision.md', markdown), [
      'llp/0001-layout.decision.md:1: ](./0002-missing.spec.md): no file llp/0002-missing.spec.md',
      'llp/0001-layout.decision.md:1: ](../README.md#swift): README.md has no heading for #swift',
      'llp/0001-layout.decision.md:3: ](#missing): llp/0001-layout.decision.md has no heading for #missing',
    ]);
  });

  it('accepts a link to a file that is not Markdown, when the file exists', () => {
    const fileExists = (file) => file === 'scripts/build.js';
    const check = (markdown) => checkRelativeLinks('llp/0001-layout.decision.md', markdown, files, fileExists);
    assert.deepEqual(check('[a](../scripts/build.js) [b](../scripts/build.js#L10)'), []);
    assert.deepEqual(check('[a](../scripts/check.js)'), [
      'llp/0001-layout.decision.md:1: ](../scripts/check.js): no file scripts/check.js',
    ]);
  });

  it('does not read code for links', () => {
    const markdown = 'Call `handlers[name](event)`.\n\n```js\nhandlers[name](event);\n```\n\n[a](missing.md)';
    assert.deepEqual(links('AGENTS.md', markdown), ['AGENTS.md:7: ](missing.md): no file missing.md']);
  });

  it('does not take a line in a code block for a heading', () => {
    assert.deepEqual(links('AGENTS.md', '[a](README.md#not-a-heading)'), [
      'AGENTS.md:1: ](README.md#not-a-heading): README.md has no heading for #not-a-heading',
    ]);
  });
});
