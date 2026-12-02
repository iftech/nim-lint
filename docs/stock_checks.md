.. title:: Stock Checks

.. importdoc:: api/lint/private/config
.. importdoc:: api/lint/checks

Lint ships with some universal project-agnostic checks.

To use them, import `lint/checks` in your [config](config.html).

# header

The [let header] check validates that the source files start with a configured string.

Use it to enforce a common file header, such as a copyright or license notice.

```nim
import lint
import lint/checks

runLint:
  sources = ["src/"]

  step "License header":
    check header:
      severity = error
      settings:
        header = """# Copyright 2026 Example Authors
# SPDX-License-Identifier: MIT
"""
        findingMsg = "missing or incorrect license header"
```

This is an ordinary `check`, not a `semCheck`, so it does not require `--semantic`.

## Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `header` | `string` | - | The exact prefix expected at the start of the file.|
| `findingMsg` | `string` | `"missing or incorrect header"` | The message reported when the prefix does not match. Override it to describe your project's header policy, or omit it to use the default. |
