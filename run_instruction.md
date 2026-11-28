# Run instructions

## Requirements

- macOS 14 or later.
- Xcode command-line tools with Swift 5.10 or later (`xcode-select --install`).
- `git` (ships with the command-line tools).

There are no third-party dependencies and nothing is downloaded during a build.

## Build and test

```bash
swift build                 # debug build of the core, the command-line tool and the app
swift test                  # unit tests
```

The tests create throwaway home folders and real git repositories in the temporary folder and
remove them afterwards. They do not read or change anything outside it.

## Run the command-line tool

```bash
swift run stayclean                      # scan this Mac
swift run stayclean repo path/to/repo    # scan a git repository
swift run stayclean indicators           # list the known campaigns
swift run stayclean selftest             # plant a sample of everything and check each is found
swift run stayclean --help
```

## Build and run the app

```bash
scripts/make-app.sh                      # release build in build/StayClean.app
open build/StayClean.app
```

`CONFIG=debug scripts/make-app.sh` makes a debug build. The script draws the icon, writes
`Info.plist` and signs the bundle for the Mac it runs on.

## Run the shell scanners

```bash
bash mac/stayclean-mac.sh                # macOS
bash repo/scan-repo.sh path/to/repo      # macOS, Linux, Git Bash on Windows
```

```powershell
powershell -ExecutionPolicy Bypass -File windows\stayclean-win.ps1
```

## Check that detection works

```bash
swift run stayclean selftest
```

Every line must read `ok` and the last line `SELF-TEST passed`. The samples are written to a
temporary folder and deleted when the test ends; nothing is planted on the machine itself.

## Check the repository with itself

```bash
swift run stayclean repo .
bash repo/scan-repo.sh .
```

Both must report no payload, including after a build, when `.build/` and `build/` hold
compiled copies of the scanner.
