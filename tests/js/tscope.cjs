const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync, spawnSync } = require('node:child_process');
const { selectTargets, mapRanges } = require('../../.github/scripts/scope.cjs');

const script = path.resolve(__dirname, '../../.github/scripts/scope.cjs');
const original = process.cwd();
const workspace = fs.mkdtempSync(path.join(os.tmpdir(), 'nim-lint-scope-'));
const git = (...args) => execFileSync('git', args, { encoding: 'utf8' }).trim();
const commit = message => { git('add', '.'); git('commit', '-qm', message); return git('rev-parse', 'HEAD'); };
const write = (file, content) => fs.writeFileSync(file, content);

try {
  process.chdir(workspace);
  git('init', '-q');
  git('config', 'user.email', 'lint@example.invalid');
  git('config', 'user.name', 'Lint test');
  git('config', 'commit.gpgsign', 'false');
  git('config', 'diff.interHunkContext', '100');
  const lines = Array.from({ length: 20 }, (_, i) => `let value${i + 1} = ${i + 1}\n`);
  write('changed.nim', lines.join(''));
  write('delete-only.nim', 'first\nsecond\nthird\n');
  write('removed.nim', 'removed\n');
  write('old name.nim', 'renamed\n');
  write('edit old.nim', lines.join(''));
  write('converted.txt', 'before\n');
  write('untouched.nim', 'untouched\n');
  const base = commit('base');
  const modified = [...lines];
  modified[2] = 'let changed3 = 30\n';
  modified[14] = 'let changed15 = 150\n';
  write('changed.nim', modified.join(''));
  write('delete-only.nim', 'first\nthird\n');
  fs.unlinkSync('removed.nim');
  fs.renameSync('old name.nim', 'new name.nim');
  fs.renameSync('edit old.nim', 'edit new.nim');
  write('edit new.nim', modified.join(''));
  fs.renameSync('converted.txt', 'converted.nim');
  write('converted.nim', 'after\n');
  write('added space.nim', 'let a = 1\nlet b = 2\n');
  write('readme.md', '# Not Nim\n');
  const head = commit('head');

  assert.deepEqual(selectTargets('diff', base, head), [
    './added space.nim:1-2', './changed.nim:3,15', './converted.nim:1', './delete-only.nim:1-2', './edit new.nim:3,15',
  ]);
  const files = selectTargets('files', base, head);
  assert.ok(files.includes('./new name.nim'));
  assert.ok(files.includes('./delete-only.nim'));
  assert.ok(!files.includes('./untouched.nim'));
  assert.ok(!files.includes('./removed.nim'));
  assert.ok(!files.includes('./readme.md'));
  assert.deepEqual(selectTargets('all'), []);
  assert.equal(selectTargets('diff', ''), undefined);
  assert.equal(selectTargets('files', '0'.repeat(40)), undefined);
  assert.throws(() => selectTargets('typo', base, head), /Invalid scope/);
  assert.deepEqual(selectTargets('diff', head, head), []);

  // Build a synthetic merge with newer base-branch edits. Selection must use
  // PR edits only, while its coordinates must refer to the merged workspace.
  git('checkout', '-qb', 'advanced-base', base);
  write('changed.nim', '// base-only insertion\n' + lines.join(''));
  write('untouched.nim', 'base-only modification\n');
  const advancedBase = commit('advanced base');
  git('merge', '--no-gpg-sign', '--no-edit', head);
  assert.deepEqual(selectTargets('diff', base, head), [
    './added space.nim:1-2', './changed.nim:4,16', './converted.nim:1', './delete-only.nim:1-2', './edit new.nim:3,15',
  ]);
  assert.deepEqual(selectTargets('diff', advancedBase, head), selectTargets('diff', base, head));
  assert.deepEqual(mapRanges([[3, 8]], [
    { before: 4, beforeCount: 2, after: 4, afterCount: 1 },
  ]), [[3, 3], [5, 7]]);
  assert.deepEqual(mapRanges([[1, 4]], [
    { before: 2, beforeCount: 0, after: 3, afterCount: 2 },
  ]), [[1, 2], [5, 6]]);
  assert.deepEqual(mapRanges([[1, 2], [10, 12]], [
    { before: 0, beforeCount: 0, after: 1, afterCount: 2 },
    { before: 5, beforeCount: 3, after: 6, afterCount: 0 },
  ]), [[3, 4], [9, 11]]);
  assert.deepEqual(mapRanges([[3, 4]], [
    { before: 3, beforeCount: 2, after: 2, afterCount: 0 },
  ]), []);

  // Exercise the same entry point as action.yml and capture exact argv without
  // a shell, including filenames containing spaces and optional CLI flags.
  fs.mkdirSync('.lint-cache');
  const fake = `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
fs.writeFileSync('argv.json', JSON.stringify(args));
if (!process.env.EMPTY_REPORT) fs.writeFileSync(args[0].slice('--report:'.length), '{}\\n');
process.exitCode = Number(process.env.LINTER_EXIT || 0);
`;
  write('.lint-cache/linter', fake);
  fs.chmodSync('.lint-cache/linter', 0o755);
  function run(env = {}) {
    write('output', '');
    return spawnSync(process.execPath, [script], { encoding: 'utf8', env: {
      ...process.env, GITHUB_EVENT_NAME: 'push', BASE: base, HEAD: head, SCOPE: 'diff', RUNNER_TEMP: workspace,
      GITHUB_OUTPUT: path.join(workspace, 'output'), SEMANTIC: 'true', GITHUB_ANNOTATIONS: 'true',
      ...env,
    } });
  }
  assert.equal(run().status, 0);
  const args = JSON.parse(fs.readFileSync('argv.json'));
  assert.deepEqual(args.slice(1), [
    '--github-annotations', '--semantic', './added space.nim:1-2', './changed.nim:4,16',
    './converted.nim:1', './delete-only.nim:1-2', './edit new.nim:3,15',
  ]);
  assert.match(fs.readFileSync('output', 'utf8'), /^report-path=.+report\.jsonl\n$/);
  assert.equal(run({ LINTER_EXIT: '4' }).status, 4);
  assert.equal(run({ EMPTY_REPORT: '1' }).status, 1);
  assert.equal(run({ SCOPE: 'all', BASE: '', HEAD: '' }).status, 0);
  assert.deepEqual(JSON.parse(fs.readFileSync('argv.json')).slice(1), ['--github-annotations', '--semantic']);
  assert.equal(run({ SCOPE: 'files', SEMANTIC: 'false', GITHUB_ANNOTATIONS: 'false' }).status, 0);
  assert.deepEqual(JSON.parse(fs.readFileSync('argv.json')).slice(1), files);
  assert.equal(run({ BASE: head, HEAD: head }).status, 0);
  assert.equal(fs.readFileSync('output', 'utf8'), '');
  assert.equal(run({ BASE: head, HEAD: head, GITHUB_EVENT_NAME: 'pull_request' }).status, 0);
  const emptyReport = fs.readFileSync('output', 'utf8').trim().slice('report-path='.length);
  assert.equal(JSON.parse(fs.readFileSync(emptyReport)).filesChecked, 0);
  assert.equal(run({ SCOPE: 'invalid' }).status, 1);
  assert.equal(fs.readFileSync('output', 'utf8'), '');
  // A checkout-side replacement/removal must not turn a changed PR line into
  // an unrelated finding target, nor fall back to linting the whole file.
  const replaced = [...modified];
  replaced[2] = '// merge-side replacement\n';
  write('changed.nim', '// base-only insertion\n' + replaced.join(''));
  fs.unlinkSync('added space.nim');
  assert.deepEqual(selectTargets('diff', base, head), [
    './changed.nim:16', './converted.nim:1', './delete-only.nim:1-2', './edit new.nim:3,15',
  ]);
  assert.equal(run({ BASE: 'missing-commit' }).status, 1);
  assert.equal(fs.readFileSync('output', 'utf8'), '');

  git('reset', '--hard', head);
  const deletionBase = git('rev-parse', 'HEAD');
  write('changed.nim', modified.slice(0, -1).join(''));
  const deletionHead = commit('only deletions');
  assert.deepEqual(selectTargets('diff', deletionBase, deletionHead), ['./changed.nim:19']);
  assert.deepEqual(selectTargets('files', deletionBase, deletionHead), ['./changed.nim']);
  assert.equal(run({ BASE: deletionBase, HEAD: deletionHead }).status, 0);
  assert.deepEqual(JSON.parse(fs.readFileSync('argv.json')).slice(-1), ['./changed.nim:19']);

  fs.mkdirSync('src');
  write('src/header.nim', '# Required license header\nlet value = 1\n');
  write('src/empty.nim', '# Required license header\n');
  const headerBase = commit('required headers');
  write('src/header.nim', 'let value = 1\n');
  write('src/empty.nim', '');
  const headerHead = commit('remove headers');
  assert.deepEqual(selectTargets('diff', headerBase, headerHead), ['./src/empty.nim:1', './src/header.nim:1']);
  if (process.env.LINT_TEST_EXECUTABLE) {
    fs.copyFileSync(process.env.LINT_TEST_EXECUTABLE, '.lint-cache/linter');
    const result = run({ BASE: headerBase, HEAD: headerHead, SEMANTIC: 'false' });
    assert.equal(result.status, 1, result.stdout + result.stderr);
    const report = fs.readFileSync('output', 'utf8').trim().slice('report-path='.length);
    const records = fs.readFileSync(report, 'utf8').trim().split('\n').map(line => JSON.parse(line));
    for (const file of ['src/header.nim', 'src/empty.nim']) {
      assert.ok(records.some(record => record.type === 'finding' && record.check === 'header' &&
        record.file === file && record.line === 1 && record.severity === 'error'));
    }
  }
  console.log('Scope flow passed: diff/files/all, line mapping, renames, deletions, argv, reports and exit codes.');
} finally {
  process.chdir(original);
  fs.rmSync(workspace, { recursive: true, force: true });
}
