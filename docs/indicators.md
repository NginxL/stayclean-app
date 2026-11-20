# Adding a campaign

A *campaign* is the set of traces one attack leaves behind. The scanner treats campaigns as
data, so a new one does not need a new release.

## Where indicator files go

The app and the `stayclean` tool load, in this order:

1. The built-in campaigns (`Sources/StayCleanCore/BuiltInIndicators.swift`).
2. Every `*.json` file in `~/.stayclean/indicators.d/`, in name order.
3. Files given with `--indicators <file>` (command-line tool only).

A campaign with an `id` that already exists replaces the earlier one, so a local file can
correct a built-in entry. A file that cannot be read is reported and skipped; it never stops a
scan. `stayclean indicators` shows what was loaded.

## File format

```json
{
  "campaigns": [
    {
      "id": "example-campaign",
      "name": "Example campaign",
      "firstSeen": "2026-01",
      "summary": "One or two sentences on what it does.",
      "references": ["Where the indicators were published"],
      "strings": ["a-string-found-only-in-the-payload"],
      "fileNames": ["payload-file-name.js"],
      "homePaths": [".hidden-staging-folder"],
      "processPatterns": ["regular expression for a running command line"],
      "packages": ["package-name@1.2.3"]
    }
  ]
}
```

Only `id` and `name` are required. [`indicators/example.json`](../indicators/example.json) is a
template that loads as it is.

| Field | Used for | Result when it matches |
|---|---|---|
| `strings` | Fixed text inside files: global packages, caches, editor extensions, Electron apps, and every file version in a repository | `BAD` |
| `fileNames` | Exact file names, in the same places | `BAD` |
| `homePaths` | Folders relative to the home folder | `BAD` |
| `processPatterns` | Command lines of running processes | `BAD` |
| `packages` | Releases published by the attackers, as `name@version`: looked up in npm, yarn, pnpm and bun lock files, in a repository's `node_modules`, and in global packages, caches and editor extensions | `BAD` |

## Rules the loader enforces

- `strings` are at least 6 characters long. Shorter ones match clean files.
- `fileNames` are plain names without folders.
- `homePaths` are relative and stay inside the home folder (no leading `/` or `~`, no `..`).
- `processPatterns` are valid regular expressions.
- `packages` name one exact version each (`name@1.2.3`), never a range or a tag.
- Every `id` is used once per file.

## Choosing good indicators

Every match is reported as an infection, so an indicator must not appear in clean software.

- Prefer strings the attacker invented: a marker variable, an exfiltration address, a
  repository description. Avoid anything a normal library would contain.
- Take indicators from a write-up that shows the payload, and note it in `references`.
- Do not add a file name that ordinary packages also use (`index.js`, `telemetry.js`).
- Prove that every entry is recognised: `stayclean selftest --indicators new.json` plants a
  sample of each string, file name, folder and package version and reports any that is missed.
- Then test for false alarms on a machine with real projects before relying on the file:
  `stayclean --indicators new.json` and `stayclean repo <folder> --indicators new.json`.

## What does not need an indicator

Some tricks are found by how they hide, not by what they contain:

- code pushed off-screen by 300 or more spaces on one line;
- long runs of invisible Unicode characters;
- text that is decoded and run in one step, and files full of machine-scrambled names;
- `.pth` files that decode or download code when Python starts;
- a redirected package registry, a system proxy, added trusted certificates;
- startup items, shell profiles, git settings and agent settings that run downloaded code.

## Adding a built-in campaign

Add it to `BuiltInIndicators.swift`. Write each content string in two halves with `split(…)`:
the halves are joined when the program runs, so neither the source file nor a compiled copy of
the scanner matches its own search. The tests check that every built-in campaign has a summary,
a reference and at least one indicator, and that no source file contains a built-in string.
