#!/usr/bin/env node
'use strict';

// Unified verification command for developers and agents:
// 1. FoundationEssentials portability lint (`scripts/check-portability.js`)
// 2. LLP reference check (`scripts/ref-check`, skipped when Python isn't installed)
// 3. Swift format lint (`scripts/swift-format.js --lint`)
// 4. `swift build`
// 5. `swift test`
// 6. Compile-check macro expansions on macOS (`scripts/check-compile.js`, skipped with `--skip-compile`)
// 7. TypeScript wrapper typecheck (`tsc --noEmit`) and build + tests (`tsc && node --test "tests/**/*.test.js"`)
// 8. End-to-end scanner wrapper check against the freshly built debug binary (`scripts/check-scan.js --binary`)
//
// Usage: node scripts/check.js [--skip-compile]

const childProcess = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const repoRoot = path.resolve(__dirname, '..');

function run(label, command, args) {
  console.log(`\n==> ${label}`);
  const result = childProcess.spawnSync(command, args, {
    cwd: repoRoot,
    stdio: 'inherit',
  });
  if (result.error) {
    throw result.error;
  }
  if (result.status !== 0) {
    throw new Error(`${label} failed with exit code ${result.status ?? 1}`);
  }
}

/**
 * Runs `scripts/ref-check`, which checks the `@ref` comments and the documents in `llp/`. It is a
 * Python script, and the other checks don't need Python, so this one is skipped without it.
 */
function runRefCheck() {
  const python = process.platform === 'win32' ? 'python' : 'python3';
  const probe = childProcess.spawnSync(python, ['--version'], { stdio: 'ignore' });
  if (probe.error || probe.status !== 0) {
    console.log(`\n==> LLP reference check (skipped: \`${python}\` not found)`);
    return;
  }
  run('LLP reference check', python, [path.join(__dirname, 'ref-check'), '--root', repoRoot]);
}

function debugBinaryPath() {
  const result = childProcess.spawnSync('swift', ['build', '--show-bin-path'], {
    cwd: repoRoot,
    encoding: 'utf8',
  });
  if (result.error) {
    throw result.error;
  }
  if (result.status !== 0) {
    throw new Error(`\`swift build --show-bin-path\` failed:\n${result.stderr}`);
  }
  const binDir = result.stdout.trim();
  const name = process.platform === 'win32' ? 'ExpoModulesMacrosTool.exe' : 'ExpoModulesMacrosTool';
  return path.join(binDir, name);
}

function main() {
  const args = process.argv.slice(2);
  let skipCompile = false;
  for (const arg of args) {
    if (arg === '--skip-compile') {
      skipCompile = true;
    } else {
      throw new Error(`Unknown option: ${arg}`);
    }
  }

  const node = process.execPath;
  const tsc = require.resolve('typescript/bin/tsc', { paths: [repoRoot] });

  run('Portability lint', node, [path.join(__dirname, 'check-portability.js')]);
  runRefCheck();
  run('Swift format lint', node, [path.join(__dirname, 'swift-format.js'), '--lint']);
  run('Swift build', 'swift', ['build']);
  run('Swift tests', 'swift', ['test']);

  const debugBinary = debugBinaryPath();
  if (process.platform === 'darwin' && !skipCompile) {
    run('Compile-check macro expansions', node, [path.join(__dirname, 'check-compile.js'), debugBinary]);
  }

  run('TypeScript typecheck', node, [tsc, '-p', 'tsconfig.json', '--noEmit']);
  run('TypeScript build', node, [tsc, '-p', 'tsconfig.json']);
  fs.chmodSync(path.join(repoRoot, 'build', 'cli.js'), 0o755);
  run('Wrapper tests', node, ['--test', 'tests/**/*.test.js']);
  run('Scanner wrapper integration check', node, [
    path.join(__dirname, 'check-scan.js'),
    '.',
    '--binary',
    debugBinary,
  ]);

  console.log('\nAll checks passed.');
}

try {
  main();
} catch (error) {
  console.error(`\nCheck failed: ${error.message}`);
  process.exit(1);
}
