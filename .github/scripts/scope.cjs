const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync, spawnSync } = require('node:child_process');

function git(args) {
  return execFileSync('git', ['--literal-pathspecs', ...args], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
}

function hunks(patch) {
  return [...patch.matchAll(/^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/gm)].map(match => ({
    before: Number(match[1]), beforeCount: Number(match[2] ?? 1),
    after: Number(match[3]), afterCount: Number(match[4] ?? 1),
  }));
}

// Keep only lines unchanged between the selected head and the checkout, moving
// their ranges past any insertions/deletions introduced by the merge or setup.
function mapRanges(ranges, changes) {
  const mapped = [];
  for (const [first, last] of ranges) {
    let cursor = first;
    let offset = 0;
    for (const change of changes) {
      const start = change.before + (change.beforeCount === 0 ? 1 : 0);
      if (cursor < start) {
        const end = Math.min(last, start - 1);
        if (cursor <= end) mapped.push([cursor + offset, end + offset]);
        cursor = end + 1;
      }
      if (cursor > last) break;
      cursor = Math.max(cursor, start + change.beforeCount);
      offset += change.afterCount - change.beforeCount;
    }
    if (cursor <= last) mapped.push([cursor + offset, last + offset]);
  }
  return mapped;
}

function selectTargets(scope, base, head) {
  if (!['diff', 'files', 'all'].includes(scope)) {
    throw new Error('Invalid scope: expected diff, files, or all.');
  }
  if (scope === 'all') return [];
  if (!base || /^0+$/.test(base)) return undefined;
  if (!head) throw new Error('Missing head commit.');
  const comparison = `${base}...${head}`;
  const entries = git(['diff', '--no-ext-diff', '--find-renames', '--name-status', '-z', '--diff-filter=ACMR', comparison, '--'])
    .split('\0');
  const files = [];
  for (let i = 0; i < entries.length - 1;) {
    const status = entries[i++];
    const previous = entries[i++];
    const file = /^[RC]/.test(status) ? entries[i++] : previous;
    if (file.endsWith('.nim')) files.push({ file, previous });
  }
  if (scope === 'files') return files.map(({ file }) => `./${file}`);

  const targets = [];
  for (const { file, previous } of files) {
    if (!fs.existsSync(file)) continue;
    const diffArgs = ['diff', '--no-ext-diff', '--no-textconv', '--unified=0', '--inter-hunk-context=0', '--no-color'];
    const changes = hunks(git([...diffArgs, '--find-renames', comparison, '--', ...new Set([previous, file])]));
    let lineCount;
    const ranges = changes.map(hunk => {
      if (hunk.afterCount > 0) return [hunk.after, hunk.after + hunk.afterCount - 1];
      // Deleted lines have no right-side coordinates. Select the surviving
      // lines on both sides of the gap (line 1 for an emptied file).
      if (lineCount === undefined) {
        const source = git(['show', `${head}:${file}`]);
        lineCount = Math.max(1, source.split('\n').length - Number(source.endsWith('\n')));
      }
      return [Math.max(1, hunk.after), Math.min(lineCount, hunk.after + 1)];
    });
    const mapped = mapRanges(ranges, hunks(git([...diffArgs, '--no-renames', head, '--', file])));
    if (mapped.length) targets.push(`./${file}:` + mapped.map(([first, last]) =>
      first === last ? `${first}` : `${first}-${last}`).join(','));
  }
  return targets;
}

function main() {
  const { SCOPE = 'diff', BASE, HEAD, RUNNER_TEMP = os.tmpdir(), GITHUB_OUTPUT,
    SEMANTIC, GITHUB_ANNOTATIONS } = process.env;
  const targets = selectTargets(SCOPE, BASE, HEAD);
  const emptyScope = targets?.length === 0 && SCOPE !== 'all';
  if (!targets || (emptyScope && process.env.GITHUB_EVENT_NAME !== 'pull_request')) {
    console.log('No Nim targets selected, nothing to do.');
    return;
  }
  console.log(SCOPE === 'all' ? 'Linting all configured sources.' : `Linting:\n${targets.join('\n')}`);
  const report = path.join(fs.mkdtempSync(path.join(RUNNER_TEMP, 'nim-lint-report-')), 'report.jsonl');
  fs.writeFileSync(report, '');
  fs.appendFileSync(GITHUB_OUTPUT, `report-path=${report}\n`);
  if (emptyScope) {
    fs.writeFileSync(report, JSON.stringify({
      type: 'summary', schemaVersion: 1, complete: true, exitCode: 0,
      hints: 0, errors: 0, filesChecked: 0, incompleteFiles: 0,
      checksRun: 0, checksSkipped: 0, elapsedMs: 0, elapsed: '0 milliseconds',
    }) + '\n');
    return;
  }
  const args = [`--report:${report}`];
  if (GITHUB_ANNOTATIONS === 'true') args.push('--github-annotations');
  if (SEMANTIC === 'true') args.push('--semantic');
  const run = spawnSync('.lint-cache/linter', [...args, ...targets], { stdio: 'inherit' });
  if (run.error) throw run.error;
  if (run.status !== 0) {
    process.exitCode = run.status || 1;
  } else if (fs.statSync(report).size === 0) {
    throw new Error('The linter returned success without producing a report. Rebuild the linter.');
  }
}

module.exports = { selectTargets, mapRanges };
if (require.main === module) {
  try { main(); }
  catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
