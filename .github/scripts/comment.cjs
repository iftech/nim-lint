const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');

const summaryMarker = '<!-- nim-lint-summary -->';

module.exports = async ({ github, context, core, reportPath, workspace }) => {
  const pr = context.payload.pull_request;
  if (context.eventName !== 'pull_request' || !pr || !reportPath || !fs.existsSync(reportPath)) return;

  const findings = [];
  let summary;
  try {
    const lines = readline.createInterface({ input: fs.createReadStream(reportPath), crlfDelay: Infinity });
    for await (const line of lines) {
      const record = JSON.parse(line);
      if (summary || record.schemaVersion !== 1) throw new Error('Invalid report');
      if (record.type === 'finding') {
        if (!['hint', 'error'].includes(record.severity) ||
            !['file', 'step', 'check', 'message'].every(key => typeof record[key] === 'string') ||
            !Number.isSafeInteger(record.line) || record.line < 1 ||
            !Number.isSafeInteger(record.column) || record.column < 1) throw new Error('Invalid finding');
        findings.push(record);
      } else if (record.type === 'summary') {
        if (typeof record.complete !== 'boolean' ||
            !Number.isInteger(record.exitCode) || record.exitCode < 0 || record.exitCode > 4 ||
            !['hints', 'errors', 'filesChecked', 'incompleteFiles', 'checksRun', 'checksSkipped']
              .every(key => Number.isSafeInteger(record[key]) && record[key] >= 0)) throw new Error('Invalid summary');
        summary = record;
      } else {
        throw new Error('Unknown report record');
      }
    }
    if (!summary) return;
    if (summary.hints !== findings.filter(finding => finding.severity === 'hint').length ||
        summary.errors !== findings.filter(finding => finding.severity === 'error').length) throw new Error('Invalid totals');
  } catch {
    core.warning('Lint report could not be read or validated; skipping PR comments.');
    return;
  }

  const repository = context.repo;
  const pull = { ...repository, pull_number: pr.number };
  try {
    const { data: current } = await github.rest.pulls.get(pull);
    if (current.state !== 'open' || current.head.sha !== pr.head.sha) {
      core.info('PR head changed or PR closed; skipping stale lint comments.');
      return;
    }

    const files = await github.paginate(github.rest.pulls.listFiles, { ...pull, per_page: 100 });
    const commentable = new Map();
    for (const file of files) {
      if (!file.patch || file.status === 'removed') continue;
      const lines = new Set();
      let rightLine;
      for (const line of file.patch.split('\n')) {
        const hunk = /^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/.exec(line);
        if (hunk) rightLine = Number(hunk[1]);
        else if (rightLine !== undefined && (line.startsWith('+') || line.startsWith(' '))) lines.add(rightLine++);
      }
      commentable.set(file.filename, lines);
    }

    // REST includes comments in resolved threads. Use current line, never original_line.
    const existing = await github.paginate(github.rest.pulls.listReviewComments, { ...pull, per_page: 100 });
    const key = (file, line, body) => JSON.stringify([file, line, body]);
    const seen = new Set(existing
      .filter(comment => !comment.in_reply_to_id && comment.side === 'RIGHT' && comment.line != null)
      .map(comment => key(comment.path, comment.line, comment.body)));

    for (const finding of findings) {
      const relative = path.isAbsolute(finding.file) ? path.relative(workspace, finding.file) : finding.file;
      const file = path.posix.normalize(relative.replaceAll('\\', '/'));
      if (!commentable.get(file)?.has(finding.line)) continue;
      const text = `${finding.step}/${finding.check}\n\n${finding.message}`;
      const badge = finding.severity === 'error'
        ? '![Error](https://img.shields.io/badge/Error-red)'
        : '![Hint](https://img.shields.io/badge/Hint-blue)';
      // A fence longer than any run in the data keeps messages literal Markdown.
      const fence = '`'.repeat(Math.max(3, ...[...text.matchAll(/`+/g)].map(match => match[0].length + 1)));
      const body = `${badge}\n\n${fence}text\n${text}\n${fence}`;
      const identity = key(file, finding.line, body);
      if (seen.has(identity)) continue;
      try {
        await github.rest.pulls.createReviewComment({
          ...pull, commit_id: pr.head.sha, path: file, line: finding.line, side: 'RIGHT', body,
        });
        seen.add(identity);
      } catch (error) {
        if (error.status !== 422) throw error;
        core.warning('GitHub could not attach a lint finding to the PR diff; see annotations and logs.');
      }
    }

    const status = summary.complete ? (summary.exitCode === 0 ? 'Passed' : 'Failed') : 'Incomplete';
    const body = `${summaryMarker}\n## Lint: ${status}\n\n` +
      `Hints: ${summary.hints}, errors: ${summary.errors}\n\n` +
      `Files checked: ${summary.filesChecked}, checks run: ${summary.checksRun}, ` +
      `checks skipped: ${summary.checksSkipped}, incomplete files: ${summary.incompleteFiles}` +
      (summary.complete ? '' : '\n\nThe run stopped early; totals cover completed files only.');
    const comments = await github.paginate(github.rest.issues.listComments, {
      ...repository, issue_number: pr.number, per_page: 100,
    });
    const previous = comments.find(comment => comment.user?.login === 'github-actions[bot]' &&
      comment.body?.startsWith(summaryMarker));
    if (previous) {
      if (previous.body !== body) await github.rest.issues.updateComment({ ...repository, comment_id: previous.id, body });
    } else {
      await github.rest.issues.createComment({ ...repository, issue_number: pr.number, body });
    }
  } catch (error) {
    core.warning(`Could not publish lint comments (HTTP ${error.status || 'unknown'}); see annotations and logs.`);
  }
};
