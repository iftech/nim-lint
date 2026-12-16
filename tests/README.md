# Tests

The Nim tests exercise public check/config/evaluation behavior using typed results:

- `theader`, `tpatterns`, `tglobals`: run one stock check against small source strings;
  compare complete location lists, not default message prose.
- `tconfig`: config imports/settings, invalid declarations, constructor compatibility.
- `trun`: selection, attribution, filtering, suppression, failures and incremental results.
- `tsemantic`: real compiler trees, symbol resolution, partial trees and diagnostics.
- `chronicles/tchecks`: grouped Chronicles message, field, and payload policies.
- `chronicles/tbounds`: real Chronicles expansion, formatters, and trusted payload types.
  Chronicles fixtures and their compiler configuration live in `chronicles/src/`.
  The top-level `tchronicles.nim` imports both tests for Nimble's non-recursive discovery.
- `texitcodes`: one compiled executable for CLI/JSON/annotation wiring and compiler
  configuration termination, which must be isolated in a subprocess.

Run `nimble test` to install test-only dependencies (including Chronicles) and execute the Nim tests.

For individual tests, run from the repository root, sequentially (Nim builds with the same project name
can otherwise collide in the compiler cache):

```sh
for test in theader tpatterns tglobals tconfig trun tsemantic texitcodes; do
  nim c -r --hints:off tests/$test.nim || exit 1
done
for test in tests/chronicles/t*.nim; do
  nim c -r --hints:off "$test" || exit 1
done
node tests/js/tcomments.cjs
node tests/js/tscope.cjs
```

`tests/linter.nim` and `tests/src/` remain a runnable documentation example, not a
shared fixture for every test. Tests create and remove their own temporary files.
The Node tests cover the separate GitHub Action integration.

The suite deliberately does not freeze default diagnostic wording, durations,
summary layout, verbosity text, or complete JSON serialization. Those are not
proxies for checking rule decisions or evaluator status.
