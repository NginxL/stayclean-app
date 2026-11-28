<p align="center">
  <img src="docs/images/banner.svg" alt="StayClean: find supply-chain backdoors before they run" width="100%">
</p>

# StayClean

**Check your Mac and your repositories for supply-chain backdoors, before they run.**

StayClean is a free, open-source scanner for developers. It looks for the tricks real npm
backdoors use: a modified npm command, poisoned editor extensions, hidden staging folders,
compromised package releases, and code hidden in build configs behind hundreds of spaces.

It only reads. It never runs `node`, `npm` or anything from what it scans, so it is safe to use
on a machine or a repository you do not trust yet.

| | |
|---|---|
| **StayClean.app** | A macOS app with one window: press *Scan This Mac*, or drop a repository folder on it. |
| **`stayclean`** | A command-line tool with the same engine, with text, Markdown and JSON output. |
| **Shell scanners** | Scripts for macOS, Windows and git repositories: no build step, nothing to install. They are their own project, [SoroushOsivand/stayclean](https://github.com/SoroushOsivand/stayclean). |

> Built after a real backdoor lived for weeks on a developer's Mac, hid inside the global npm and
> VS Code, and **survived a full wipe** because the machine was restored from infected sources.
> These are the checks that finally found it, turned into tools anyone can use.

<p align="center">
  <img src="docs/images/app-repo-scan.png" alt="StayClean after scanning a repository that hides code behind spaces and pins a compromised chalk release" width="720">
</p>

## Quick start

Build the app (macOS 14 or later, Xcode command-line tools):

```bash
git clone https://github.com/SoroushOsivand/stayclean-app.git ~/stayclean-app
```

```bash
cd ~/stayclean-app && scripts/make-app.sh && open build/StayClean.app
```

Or scan right now with the [shell scanners](https://github.com/SoroushOsivand/stayclean), with
nothing to build:

```bash
git clone https://github.com/SoroushOsivand/stayclean.git ~/stayclean
```

```bash
bash ~/stayclean/mac/stayclean-mac.sh
```

```bash
bash ~/stayclean/repo/scan-repo.sh path/to/repo
```

## The attacks, and the answer to each

<p align="center">
  <img src="docs/images/attack-chain.svg" alt="Five stages of an attack on a developer (get in, run, hide, stay, steal) and the StayClean check for each" width="100%">
</p>

An attack on a developer has five stages, and StayClean has checks for every one. Each method,
the public incidents that used it, and what you can do yourself are described in
**[docs/attacks.md](docs/attacks.md)**.

| Incident | Year | Method | StayClean |
|---|---|---|---|
| Padded build-config backdoor | 2026 | Code behind hundreds of spaces, modified npm command, hidden folders | Found by shape and by marker |
| Shai-Hulud and Shai-Hulud 2.0 | 2025 | npm worm that steals tokens and republishes itself | Markers, file names, staging folder |
| `chalk` and `debug` | 2025 | Phished maintainer, wallet-address swapper | Exact compromised releases in lock files |
| Nx "s1ngularity" | 2025 | Install script that uses AI tools to find secrets | Exact compromised releases, marker |
| GlassWorm, rules-file backdoor | 2025 | Invisible Unicode in extensions and AI rules files | Invisible-text check |
| `tj-actions/changed-files` | 2025 | CI workflow prints every secret | Workflow check |
| "Contagious Interview" | 2023 onwards | Fake recruiter's test repository | Repository scan before install or open |
| Trojan Source | 2021 | Text-direction characters reorder code | Direction-control check |

## What it checks

| | macOS | Windows | Repo |
|---|:-:|:-:|:-:|
| npm CLI tampering (`npm/lib/cli.js` size) for Homebrew, nvm, volta, fnm, asdf, nodenv, nvm-windows | ✅ | ✅ | |
| Known backdoor markers in global packages, the npx cache, VS Code / Cursor / Windsurf extensions | ✅ | ✅ | |
| The **padding trick**: code pushed off-screen by 300+ spaces on one line | ✅ | ✅ | ✅ |
| Electron apps (`app.asar`) carrying markers | ✅ | ✅ | |
| Hidden staging folders like `~/.node_module` and `~/.node_modules` | ✅ | ✅ | |
| Running payload processes, and `node` processes with huge inline code | ✅ | ✅ | |
| Startup items that launch node, npx, base64 or `curl \| sh` (LaunchAgents, Run keys, scheduled tasks, shell profiles) | ✅ | ✅ | |
| Protection settings: FileVault/BitLocker, firewall, SIP, Gatekeeper, Defender, outbound firewall, `npm ignore-scripts` | ✅ | ✅ | |
| Every **branch, remote branch, tag and the stash**, plus the working tree and `node_modules` | | | ✅ |
| Things that run code on install or open: lifecycle scripts, `.husky`, `.githooks`, `.vscode` tasks, `.npmrc`, `yarnPath`, non-registry dependencies, suspiciously large build configs | | | ✅ |
| AI-agent settings (`.claude/`, `.cursor/`, `CLAUDE.md`, `AGENTS.md`, `.mcp.json`) that run hooks or **pre-approve shell commands** | | | ✅ |

The app and the `stayclean` tool also check:

- **Known campaigns as data**: the padded build-config backdoor (2026), both Shai-Hulud npm
  worms (2025), the chalk/debug wallet clipper (2025) and the Nx "s1ngularity" token stealer
  (2025). New ones are added as a JSON file, without changing the scanner:
  see [docs/indicators.md](docs/indicators.md).
- **Invisible text**: long runs of invisible Unicode characters that hide code or instructions
  in editor extensions and repositories, and text-direction controls in source files.
- **SSH**: keys allowed to log in, scripts that run on login, commands in `~/.ssh/config`.
- **Package manager and git settings**: an npm or pip registry that is not the official one,
  `yarnPath`, git settings that run a program (`core.hooksPath`, `core.fsmonitor`,
  `core.sshCommand`, filters), URL rewrites and plain-text credentials.
- **AI coding agents**: MCP servers that download and run an unpinned package every time they
  start, and agents set to run every command without asking.
- **Inside a repository's `.git` folder**: active hooks and settings that run programs. These
  are not part of any commit, so a copied or unpacked repository can carry them unnoticed.
- **Cron jobs**, library injection in launch items, and switched-off automatic security updates.
- **Known compromised releases**: every version pinned in an npm, yarn, pnpm or bun lock file,
  and every installed package, is compared with the releases attackers published in the listed
  campaigns (for example `chalk@5.6.1` and `nx@21.5.0`).
- **Obfuscated code**: text that is decoded and run in one step (`eval` of a base64 string), and
  files full of machine-scrambled names, in repositories, global packages and editor extensions.
- **Python startup**: `.pth` files whose import line decodes or downloads code. Python runs them
  on every start, before any script.
- **Network redirection**: a package registry or GitHub redirected in the hosts file, a system
  proxy or proxy script, certificates added as trusted, configuration profiles, and npm or git
  told to skip certificate checks.
- **Injected environment**: shell startup files or a login session that load code into every
  Node program (`NODE_OPTIONS=--require`), inject a library, or replace `sudo` with an alias.
- **CI workflows** that read every repository secret at once, pipe a download into a shell or
  run on a self-hosted runner, and a Mac that is itself registered as a build runner.

## Does it really detect them?

Run the detection test. It plants a harmless sample of **every** indicator of every campaign
and of every trick above in a temporary folder, scans that folder with the real checks, and
lists each sample as recognised or missed. Clean samples are scanned too and must raise no alarm.

```bash
stayclean selftest           # or the Test Detection button in the app
```

Campaigns added in `~/.stayclean/indicators.d/` are tested the same way, so a new indicator
file can be proven to work before it is relied on. The same test runs with the unit tests and
in CI.

No scanner can promise that a machine is clean. This one finds the campaigns and tricks it
knows; a new attack that uses none of them is not found until its indicators are added. A clean
result means "none of the known signs", not "nothing can be wrong".

Results are one of **`clean`**, **`warnings`** (worth a look, often settings) or **`INFECTED`**.
In a terminal the result is shown as a big colored banner (green, yellow or red). Reports, logs and
piped output stay plain. Use `NO_COLOR=1` to turn colors off, or `FORCE_COLOR=1` (macOS) / `-Color` (Windows) to force them.

## The macOS app

Needs macOS 14 or later and Xcode's command-line tools to build.

```bash
scripts/make-app.sh          # builds build/StayClean.app
open build/StayClean.app
```

- **Scan This Mac** runs every check and shows the answer first: clean, things to look at, or
  backdoor found. Checks that need attention are open; the rest are one line each.
- **Scan a Repository…**, or drop a folder on the window, scans a repository before you install,
  build or open it.
- **Save Report** writes the result as a Markdown file. **Campaigns** lists what the scanner knows.
- **Test Detection** plants a sample of everything the scanner looks for and shows that each is found.
- Right-click a finding to show the file in Finder or copy the line.

<p align="center">
  <img src="docs/images/app-test-detection.png" alt="The Test Detection sheet: all 103 samples recognised" width="560">
</p>

The app is read-only: it never runs, changes or uploads what it scans, and it makes no network
connections. It is signed for the Mac it was built on; it is not notarised.

To start it with a scan, for a shortcut or a login item:

```bash
open -a StayClean --args --scan
open -a StayClean --args --repo=/path/to/repository
```

## The command-line tool

```bash
swift build -c release
.build/release/stayclean                     # scan this Mac
.build/release/stayclean repo path/to/repo   # scan a repository
.build/release/stayclean indicators          # list known campaigns
.build/release/stayclean selftest            # prove that every method recognises its sample
```

Options: `--json`, `--markdown`, `--quiet`, `--report`, `--report-dir <folder>`,
`--indicators <file>`. Exit codes are `0` clean, `1` infected or payload found, `2` warnings
only, `64` usage error. The app bundle carries the same tool at
`StayClean.app/Contents/Resources/stayclean`.

## The shell scanners

The shell scanners are the first version of StayClean and a project of their own:
**[SoroushOsivand/stayclean](https://github.com/SoroushOsivand/stayclean)**. They need no build
and run on macOS, Windows and anywhere with bash. Use that repository for the scripts, the
daily schedule, the GitHub Action and the agent skill described below; a copy is kept here in
`mac/`, `windows/` and `repo/` so the app and the scripts are tested together.

**macOS**
```bash
git clone https://github.com/SoroushOsivand/stayclean.git ~/stayclean
bash ~/stayclean/mac/stayclean-mac.sh
```

**Windows** (PowerShell)
```powershell
git clone https://github.com/SoroushOsivand/stayclean.git $HOME\stayclean
powershell -ExecutionPolicy Bypass -File $HOME\stayclean\windows\stayclean-win.ps1
```

**Scan a repo before `npm install`, a build, or opening it in an editor** (macOS, Linux, or Git Bash on Windows)
```bash
bash ~/stayclean/repo/scan-repo.sh path/to/repo
```
A `PAYLOAD` line means stop: don't install, build or open that repo. `REVIEW` lines are things
that *can* run code. Read them before you install.

A safe install order for a repo you just cloned:
1. `scan-repo.sh` → no `PAYLOAD`, and you've read the `REVIEW` lines
2. `npm ci --ignore-scripts`
3. `scan-repo.sh` again (now it covers `node_modules` too)
4. `npm rebuild` only if the project needs its packages' build steps
5. The machine scan again

Tip: run `npm config set ignore-scripts true` once, so nothing runs on install unless you allow it.

## Daily checks and alerts on your other devices

Run a scan every day at 09:00, save a Markdown report, and get a push notification on your
phone or another computer:

```bash
bash ~/stayclean/mac/stayclean-mac.sh --install-schedule          # macOS
```
```powershell
powershell -ExecutionPolicy Bypass -File $HOME\stayclean\windows\stayclean-win.ps1 -InstallSchedule   # Windows
```

Alerts use [ntfy](https://ntfy.sh), a free and open-source push service with apps for iOS,
Android and desktop:
1. Install the ntfy app on your phone and subscribe to a **long random topic name**
   (for example `stayclean-7f3k9x2q8w`). Anyone who knows the name can read it, so make it
   unguessable, or [self-host ntfy](https://docs.ntfy.sh/install/).
2. Put it in `~/.stayclean/env` (Windows: `%USERPROFILE%\.stayclean\env`):
   ```
   STAYCLEAN_NTFY_TOPIC=stayclean-7f3k9x2q8w
   # STAYCLEAN_NTFY_URL=https://ntfy.example.com   (if self-hosted)
   ```

Only a one-line summary is sent, like `stayclean MacBook: clean (0 bad, 0 warnings)`. Never file
paths or report contents. Full reports stay local in `~/.stayclean/reports/`. Remove the schedule
with `--uninstall-schedule` / `-UninstallSchedule`.

## In CI (GitHub Action)

Fail any pull request that adds the padding trick or a known marker, on any branch or tag:

```yaml
- uses: actions/checkout@v4
  with:
    fetch-depth: 0
- uses: SoroushOsivand/stayclean@v0.1.1
```

## With Claude Code (or another AI coding agent)

`skills/stayclean/SKILL.md` teaches an agent to scan first, report instead of "fixing", and never
run npm or node in a repo before it passes. Install it for Claude Code:

```bash
mkdir -p ~/.claude/skills && cp -R ~/stayclean/skills/stayclean ~/.claude/skills/
```

Then ask: *"Is this machine clean?"* or *"Scan this repo before we install."* Other agents can
use the same file as a prompt.

## If it says INFECTED

1. **Stop** running npm, node, builds and editors on that machine. Don't type passwords into it.
2. **From another, clean device:** revoke GitHub/npm/cloud tokens, sign out all sessions,
   add a passkey, and rotate every secret that was on the machine (`.env`, keystores, API keys).
3. **Take your code, not the machine.** Move repos as `git bundle` files (history only, no
   hooks or config) and scan each one with `scan-repo.sh` on the clean side. Leave behind
   `node_modules`, apps, dotfolders, `~/Library`, build outputs and editor extensions.
4. **Reinstall from scratch.** Don't use Migration Assistant, Time Machine or a backup of the
   infected machine, because that's how backdoors survive a wipe.
5. Run stayclean on the new machine, then daily.

## Limits

stayclean is a focused tripwire, not an antivirus. It finds a known family of JavaScript
supply-chain tricks and the places they hide. A `clean` result doesn't prove a machine is safe.
Keep your OS protections on, use an outbound firewall
([LuLu](https://objective-see.org/products/lulu.html) on macOS), and never run a "test task"
repo from a stranger on your main machine. Use a throwaway VM.

Found a new marker or hiding place? Please open an issue or see [SECURITY.md](SECURITY.md).

## Roadmap

StayClean is kept up to date as new campaigns appear. Planned next:

- **Windows app** with the same engine as the Mac app. Windows has the PowerShell scanner
  (`windows/stayclean-win.ps1`) today; it covers the original checks, not yet the newer ones.
- **Linux** support for the command-line tool.
- **A signed, notarised download** of the Mac app, so nothing has to be built.
- **New campaigns** as indicator files as soon as they are public, and more hiding tricks as
  they are found.

Seen something new? Open an issue with the pattern, or add an indicator file:
[docs/indicators.md](docs/indicators.md).

## Development

```bash
swift build        # core, command-line tool and app
swift test         # unit tests; they build throwaway home folders and git repositories
```

The code has no third-party dependencies. `Sources/StayCleanCore` holds the checks, each one a
small type with its own tests; `Sources/stayclean` and `Sources/StayCleanApp` are thin layers
over it. See [run_instruction.md](run_instruction.md) for the full steps.

## History of this repository

The shell scanners were written in September 2026, after the incident described above, and are
published as [SoroushOsivand/stayclean](https://github.com/SoroushOsivand/stayclean). The
Swift core, the command-line tool and the macOS app were added in November 2026. They were
prepared with AI assistance.

## Author

Made by **Soroush Osivand**. If stayclean helped you, a ⭐ or a shout-out means a lot.

- GitHub: [@SoroushOsivand](https://github.com/SoroushOsivand)
- LinkedIn: [linkedin.com/in/SoroushOsivand](https://www.linkedin.com/in/SoroushOsivand)
- X: [@SoroushOsivand](https://x.com/SoroushOsivand)

Licensed under the [MIT License](LICENSE).
