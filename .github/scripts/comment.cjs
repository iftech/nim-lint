const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');

const summaryMarker = '<!-- nim-lint-summary -->';

module.exports = async ({ github, context, core, reportPath, workspace, annotations = false, summaryComment = true }) => {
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
        if (typeof record.complete !== 'boolean' || typeof record.elapsed !== 'string' ||
            !Number.isInteger(record.exitCode) || record.exitCode < 0 || record.exitCode > 4 ||
            !['hints', 'errors', 'filesChecked', 'incompleteFiles', 'checksRun', 'checksSkipped', 'elapsedMs']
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

    const currentFindings = new Set();
    let outsideDiff = false;
    for (const finding of findings) {
      const relative = path.isAbsolute(finding.file) ? path.relative(workspace, finding.file) : finding.file;
      const file = path.posix.normalize(relative.replaceAll('\\', '/'));
      const badge = finding.severity === 'error'
        ? '![Lint: error](https://img.shields.io/badge/Lint-error-red)'
        : '![Lint: hint](https://img.shields.io/badge/Lint-hint-blue)';
      const checkLabel = encodeURIComponent(finding.check.replaceAll('-', '--').replaceAll('_', '__'));
      const checkAlt = finding.check.replace(/([\\\[\]])/g, '\\$1').replace(/[\r\n]+/g, ' ');
      const checkBadge = `![check: ${checkAlt}](https://img.shields.io/badge/check-${checkLabel}-white)`;
      const body = `${badge} ${checkBadge}\n\n${finding.message}`;
      const identity = key(file, finding.line, body);
      currentFindings.add(identity);
      if (!commentable.get(file)?.has(finding.line)) {
        outsideDiff = true;
        continue;
      }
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

    if (summary.complete) {
      for (const comment of existing) {
        if (comment.user?.login !== 'github-actions[bot]' || comment.in_reply_to_id ||
            comment.side !== 'RIGHT' || !/^!\[Lint: (?:error|hint)\]\(https:\/\/img\.shields\.io\/badge\/Lint-(?:error-red|hint-blue)\) !\[check: /.test(comment.body)) continue;
        if (!currentFindings.has(key(comment.path, comment.line, comment.body))) {
          await github.rest.pulls.deleteReviewComment({ ...repository, comment_id: comment.id });
        }
      }
    }

    if (!summaryComment) return;

    const badges = [];
    if (summary.hints > 0) badges.push(`![hints: ${summary.hints}](https://img.shields.io/badge/hints-${summary.hints}-blue)`);
    if (summary.errors > 0) badges.push(`![errors: ${summary.errors}](https://img.shields.io/badge/errors-${summary.errors}-red)`);
    if (badges.length === 0) badges.push('![Lint: no findings](https://img.shields.io/badge/no_findings-green)');
    const detailsUrl = annotations
      ? `${pr.html_url}/files`
      : `${context.serverUrl || 'https://github.com'}/${repository.owner}/${repository.repo}/actions/runs/${context.runId}`;
    const body = `${summaryMarker}\n[![Lint](https://img.shields.io/badge/Lint-black)](https://iftech.github.io/nim-lint/) ${badges.join(' ')}\n\n` +
      '<details>\n\n' +
      '| statistic | value |\n| --- | --- |\n' +
      `| files checked | ${summary.filesChecked} |\n` +
      `| checks run | ${summary.checksRun} |\n` +
      `| checks skipped | ${summary.checksSkipped} |\n` +
      `| incomplete files | ${summary.incompleteFiles} |\n` +
      `| total time | ${summary.elapsed} |\n\n</details>` +
      (summary.complete ? '' : '\n\nthe run stopped early; totals cover completed files only.') +
      (outsideDiff ? `\n\nsome findings are outside the PR diff. [${annotations ? 'view files changed' : 'view logs'}](${detailsUrl})` : '');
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
