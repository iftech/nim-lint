// Exercise the action's complete commenting entry point with an in-memory GitHub API.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const comment = require('../../.github/scripts/comment.cjs');

const reportPath = path.join(__dirname, 'comment-report.jsonl');
const context = {
  eventName: 'pull_request', repo: { owner: 'owner', repo: 'repo' }, runId: 123,
  payload: { pull_request: { number: 7, html_url: 'https://github.com/owner/repo/pull/7', head: { sha: 'head' } } },
};
const finding = (file, line, message = 'Use `k` prefix\nsecond line') => ({
  type: 'finding', schemaVersion: 1, file, line, column: 1,
  step: 'Naming', check: 'constNames', severity: 'error', message,
});
const summary = (errors, complete = true) => ({
  type: 'summary', schemaVersion: 1, complete, exitCode: complete ? 1 : 4,
  hints: 0, errors, filesChecked: 2, incompleteFiles: 1, checksRun: 10, checksSkipped: 2, elapsedMs: 42, elapsed: '42 milliseconds',
});

async function main() {
  const reviews = [];
  const summaries = [];
  const warnings = [];
  let nextId = 1;
  let writes = 0;
  let deniedStatus;
  let summaryReads = 0;
  const github = {
    rest: {
      pulls: {
        get: async () => ({ data: { state: 'open', head: { sha: 'head' } } }),
        deleteReviewComment: async ({ comment_id }) => {
          const index = reviews.findIndex(comment => comment.id === comment_id);
          assert.ok(index >= 0);
          reviews.splice(index, 1);
          writes++;
        },
        listFiles: 'files', listReviewComments: 'reviews',
        createReviewComment: async params => {
          if (deniedStatus) throw Object.assign(new Error(), { status: deniedStatus });
          reviews.push({ ...params, id: nextId++, user: { login: 'github-actions[bot]' } });
          writes++;
        },
      },
      issues: {
        listComments: 'summaries',
        createComment: async params => {
          summaries.push({ ...params, id: 1, user: { login: 'github-actions[bot]' } });
          writes++;
        },
        updateComment: async params => { Object.assign(summaries[0], params); writes++; },
      },
    },
    paginate: async (method, params) => {
      assert.equal(params.per_page, 100);
      if (method === 'files') return [
        { filename: 'src/renamed.nim', status: 'renamed', patch: '@@ -1,3 +1,3 @@\n context\n-old\n+new\n tail' },
        { filename: 'src/binary.nim' },
      ];
      if (method === 'reviews') return [...reviews];
      if (method === 'summaries') { summaryReads++; return summaries; }
      assert.fail('Unexpected API request');
    },
  };
  const run = async (records, event = 'pull_request', annotations = false, summaryComment) => {
    fs.writeFileSync(reportPath, records.map(record => JSON.stringify(record)).join('\n') + '\n');
    await comment({ github, context: { ...context, eventName: event },
      core: { info() {}, warning(message) { warnings.push(message); } },
      reportPath, workspace: __dirname, annotations, summaryComment });
  };
  const findings = [
    finding('src/renamed.nim', 1), // Context line is commentable on the right.
    finding('src/renamed.nim', 2),
    finding('src/renamed.nim', 2), // Duplicate in the same report.
    finding('src/renamed.nim', 100), // Outside a hunk.
    finding('src/binary.nim', 1), // No usable patch.
  ];
  await run([...findings, summary(5)]);
  assert.equal(reviews.length, 2);
  assert.equal(reviews[0].commit_id, 'head');
  assert.equal(reviews[0].side, 'RIGHT');
  assert.equal(reviews[0].body,
    '![Lint: error](https://img.shields.io/badge/Lint-error-red) ' +
    '![check: constNames](https://img.shields.io/badge/check-constNames-white)\n\n' +
    'Use `k` prefix\nsecond line');
  assert.equal(summaries.length, 1);
  assert.match(summaries[0].body, /errors: 5/);
  assert.doesNotMatch(summaries[0].body, /lint: run|hints: 0|lint: no findings/);
  assert.ok(summaries[0].body.includes('| incomplete files | 1 |'));
  assert.ok(summaries[0].body.startsWith(
    '<!-- nim-lint-summary -->\n[![Lint](https://img.shields.io/badge/Lint-black)](https://iftech.github.io/nim-lint/) ' +
    '![errors: 5](https://img.shields.io/badge/errors-5-red)\n\n' +
    '<details>\n\n' +
    '| statistic | value |\n| --- | --- |\n' +
    '| files checked | 2 |\n| checks run | 10 |\n| checks skipped | 2 |\n' +
    '| incomplete files | 1 |\n| total time | 42 milliseconds |\n\n</details>'
  ));
  assert.doesNotMatch(summaries[0].body, /Exit code|commentable diff lines/);
  assert.ok(summaries[0].body.includes('some findings are outside the PR diff. [view logs](https://github.com/owner/repo/actions/runs/123)'));
  const initialWrites = writes;
  reviews[0].isResolved = true; // Resolution must not affect duplicate detection.
  await run([...findings, summary(5)]);
  assert.equal(writes, initialWrites);

  await run([...findings, summary(5)], 'pull_request', true);
  assert.ok(summaries[0].body.includes('[view files changed](https://github.com/owner/repo/pull/7/files)'));

  // Current lines, not original lines, determine identity after code moves.
  reviews[0].original_line = 1;
  reviews[0].line = 3;
  await run([finding('src/renamed.nim', 3), summary(1, false)]);
  assert.equal(reviews.length, 2);
  assert.equal(summaries.length, 1);
  assert.doesNotMatch(summaries[0].body, /lint: run/);
  assert.ok(summaries[0].body.includes('</details>\n\nthe run stopped early; totals cover completed files only.'));
  assert.ok(!summaries[0].body.includes('outside the PR diff'));
  assert.doesNotMatch(summaries[0].body, /Exit code/);
  await run([finding('src/renamed.nim', 2, 'Changed message'), summary(1)]);
  assert.equal(reviews.length, 1);

  const beforeSkipped = writes;
  await run([finding('src/renamed.nim', 1)]); // Interrupted, no summary.
  await run([...findings, summary(5)], 'push');
  await run([...findings, summary(5)], 'merge_group');
  github.rest.pulls.get = async () => ({ data: { state: 'open', head: { sha: 'new-head' } } });
  await run([...findings, summary(5)]);
  assert.equal(writes, beforeSkipped);
  github.rest.pulls.get = async () => ({ data: { state: 'open', head: { sha: 'head' } } });
  deniedStatus = 403;
  await run([finding('src/renamed.nim', 1, 'Another finding'), summary(1)]);
  assert.equal(writes, beforeSkipped);
  assert.equal(warnings.length, 1);
  assert.match(warnings[0], /HTTP 403/);
  deniedStatus = 422;
  await run([finding('src/renamed.nim', 1, 'Unattachable'), summary(1, false)]);
  assert.equal(reviews.length, 1);
  assert.match(summaries[0].body, /the run stopped early/);
  assert.equal(warnings.length, 2);
  const beforeInvalid = writes;
  await run([finding('src/renamed.nim', 1), summary(2)]);
  assert.equal(writes, beforeInvalid);
  assert.match(warnings[2], /validated/);
  deniedStatus = undefined;
  const hint = { ...finding('src/renamed.nim', 1, 'A hint'), severity: 'hint' };
  await run([hint, { ...summary(0), hints: 1, exitCode: 0 }]);
  assert.ok(reviews.at(-1).body.startsWith('![Lint: hint](https://img.shields.io/badge/Lint-hint-blue)'));
  assert.ok(summaries[0].body.startsWith(
    '<!-- nim-lint-summary -->\n[![Lint](https://img.shields.io/badge/Lint-black)](https://iftech.github.io/nim-lint/) ![hints: 1](https://img.shields.io/badge/hints-1-blue)\n\n'
  ));
  assert.doesNotMatch(summaries[0].body, /errors: 0|lint: run|lint: no findings/);
  await run([hint, finding('src/renamed.nim', 2), { ...summary(1), hints: 1 }]);
  assert.ok(summaries[0].body.includes(
    '![hints: 1](https://img.shields.io/badge/hints-1-blue) ' +
    '![errors: 1](https://img.shields.io/badge/errors-1-red)'
  ));
  const unrelated = [
    { ...reviews[0], id: nextId++, user: { login: 'reviewer' } },
    { ...reviews[0], id: nextId++, body: 'Another action' },
    { ...reviews[0], id: nextId++, in_reply_to_id: reviews[0].id },
  ];
  reviews.push(...unrelated);
  reviews[0].line = null;
  await run([{ ...summary(0), exitCode: 0, incompleteFiles: 0 }]);
  assert.ok(summaries[0].body.startsWith(
    '<!-- nim-lint-summary -->\n[![Lint](https://img.shields.io/badge/Lint-black)](https://iftech.github.io/nim-lint/) ![Lint: no findings](https://img.shields.io/badge/no_findings-green)\n\n'
  ));
  assert.doesNotMatch(summaries[0].body, /hints: 0|errors: 0|lint: run/);
  assert.deepEqual(reviews, unrelated);
  const previousSummary = summaries[0].body;
  const previousReads = summaryReads;
  const previousReviews = reviews.length;
  const newFinding = finding('src/renamed.nim', 2, 'Summary disabled');
  await run([newFinding, summary(1)], 'pull_request', false, false);
  assert.equal(reviews.length, previousReviews + 1);
  assert.equal(summaries[0].body, previousSummary);
  assert.equal(summaryReads, previousReads);
  summaries.length = 0;
  await run([newFinding, summary(1)], 'pull_request', false, false);
  assert.equal(summaries.length, 0);
  assert.equal(summaryReads, previousReads);
  await run([newFinding, summary(1)]);
  assert.equal(summaries.length, 1);
  console.log('Commenting flow passed: diff lines, deduplication, summary updates, partial reports, skipped events and permission denial.');
}

main().catch(error => { console.error(error); process.exitCode = 1; })
  .finally(() => { if (fs.existsSync(reportPath)) fs.unlinkSync(reportPath); });
