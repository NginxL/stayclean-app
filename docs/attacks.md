# Attack methods and what StayClean does about each

This page lists the ways a backdoor reaches a developer's machine, the public incidents where
each one was used, and the check in StayClean that answers it. It also says plainly what
StayClean does not cover.

![The five stages of an attack and the matching checks](images/attack-chain.svg)

An attack on a developer has five stages: **get in**, **run**, **hide**, **stay**, **steal**.
Stopping it at any one stage is enough, so StayClean has checks for all five.

## Incidents this is built on

| When | Incident | What happened |
|---|---|---|
| 2018 | `event-stream` | A new maintainer added a dependency that stole from one specific Bitcoin wallet app. |
| 2021 | `ua-parser-js` | The maintainer's npm account was taken over; three releases installed a password stealer and a coin miner. |
| 2021 | Trojan Source | Researchers showed that text-direction characters make code read differently to a person than to a compiler. |
| 2023 onwards | "Contagious Interview" | Fake recruiters send developers a "test task" repository that runs malware when installed or opened. |
| Dec 2024 | Ultralytics | A build workflow was tricked into running attacker code, and poisoned releases reached PyPI. |
| Mar 2025 | `tj-actions/changed-files` | A popular GitHub Action was changed to print every CI secret into the build log. |
| Mar 2025 | Rules-file backdoor | Invisible characters in AI-assistant rules files carried hidden instructions to the assistant. |
| Aug 2025 | Nx "s1ngularity" | Poisoned `nx` releases used the AI command-line tools on the machine to search for secrets, then published them. |
| Sep 2025 | `chalk` and `debug` | A phished maintainer; releases with billions of weekly downloads swapped crypto wallet addresses. |
| Sep 2025 | Shai-Hulud | The first npm worm: it stole tokens, then used them to publish itself into the victim's own packages. |
| Oct 2025 | GlassWorm | Editor extensions carried their payload in invisible Unicode characters. |
| Nov 2025 | Shai-Hulud 2.0 | The worm returned, running before install and hiding in a fake Bun installer. |
| Sep 2026 | Padded build config | The incident behind this project, described below. |

### The incident behind this project

In September 2026 a backdoor lived for weeks on the author's Mac. The code sat in ordinary
build configuration files, on a line that looked empty: the real code started after several
hundred spaces, far past the right edge of any editor window. Once it ran, it changed the
global `npm` command and editor extensions, kept copies in hidden folders in the home folder
(`~/.node_module`), and came back after the Mac was wiped, because the Mac was restored from
sources that were already infected.

Antivirus did not find it. A plain search for the spaces did. StayClean is that search, and
everything learned afterwards, turned into a tool.

## 1. Get in

### Hijacked package releases
**How it works.** The attacker takes over a maintainer's account, usually with a phishing
email, and publishes a new version of a package you already use. Your next install fetches it.

**StayClean.** Every version pinned in `package-lock.json`, `npm-shrinkwrap.json`, `yarn.lock`,
`pnpm-lock.yaml` or `bun.lock`, and every installed package, is compared with the exact
releases attackers published (for example `chalk@5.6.1`, `debug@4.4.2`, `nx@21.5.0`). A match
is reported as infected, with the campaign named.

**You.** Commit a lock file. Install with `npm ci --ignore-scripts`. Wait a few days before
taking a brand-new release of anything.

### "Test task" repositories
**How it works.** Someone posing as a recruiter or a client sends a repository and asks you to
run it. The code that hurts you is in a build config, an install script or an editor task, not
in the files you are asked to look at.

**StayClean.** `stayclean repo <folder>` reads the repository without running anything from
it. Drop the folder on the app for the same scan. A `PAYLOAD` result means do not install,
build or open it.

**You.** Never run a stranger's repository on your main machine. Use a throwaway virtual machine.

### Poisoned editor extensions and global tools
**How it works.** Extensions for VS Code, Cursor and Windsurf run with your full rights and
update themselves. So do globally installed packages and the `npx` cache.

**StayClean.** Searches every extension, global package, `npx` cache entry and Electron app
bundle for campaign markers, padding, invisible text and obfuscated code.

## 2. Run

### Install scripts
**How it works.** `preinstall`, `install` and `postinstall` scripts run on `npm install`,
before you have read a line of the package.

**StayClean.** Lists every lifecycle script, `.npmrc` setting, `yarnPath`, and dependency that
does not come from the registry. Warns when `npm ignore-scripts` is off.

**You.** `npm config set ignore-scripts true`, once.

### Code that runs when a folder is opened
**How it works.** A `.vscode/tasks.json` task with `runOn: folderOpen` starts as soon as the
editor opens the folder. Git hooks (`.husky`, `.githooks`) run on commit or checkout.

**StayClean.** Reports tasks that start by themselves, hook folders and their contents.

### What is inside `.git`
**How it works.** Hooks in `.git/hooks` and settings in `.git/config` such as
`core.fsmonitor`, `core.sshCommand`, `core.hooksPath` and filters make git run a program. They
are not part of any commit, so no review shows them, yet a zipped or copied repository carries
them along.

**StayClean.** Reads the `.git` folder directly and reports active hooks and every setting
that runs a program, in the repository and in your global git settings.

**You.** Move repositories between machines as `git bundle` files or fresh clones. Both carry
history only.

### AI coding agents
**How it works.** Agent settings in a repository (`.claude/`, `.cursor/`, `.mcp.json`,
`AGENTS.md`) can define hooks that run commands, or pre-approve shell commands so the agent
never asks. An MCP server started with `npx -y some-package` downloads and runs whatever that
package is today. Hidden text in a rules file can give the agent instructions you cannot see.

**StayClean.** Reports hooks, pre-approved shell commands, agents set to run everything
without asking, MCP servers that fetch an unpinned package on every start, and invisible text
in rules files.

## 3. Hide

### Padding
**How it works.** Code is placed after hundreds of spaces on one line. Editors, diffs and code
review show an empty-looking line.

**StayClean.** Reports any line with code after 300 or more spaces, in every file of every
branch, tag and the stash.

### Invisible and reordered text
**How it works.** Unicode has characters with no width, and characters that change the
direction of text. The first kind can carry a whole payload that a person cannot see. The
second makes code display in a different order than it runs.

**StayClean.** Reports long runs of invisible characters and text-direction controls in
source files.

### Obfuscation
**How it works.** The payload is stored as base64 or character codes and turned back into code
at the moment it runs, or the whole file is passed through a tool that renames everything to
`_0x3fa2…`.

**StayClean.** Reports text that is decoded and run in one step (`eval` or `Function` around
`atob`, `Buffer.from`, `String.fromCharCode` and similar), and files with 50 or more
machine-scrambled names.

### Old branches and tags
**How it works.** The payload is removed from `main` but stays in another branch, a tag or the
stash, ready to be checked out or merged later.

**StayClean.** Scans every local branch, remote branch, tag and the stash, not only the files
you see.

## 4. Stay

| Where it stays | What StayClean checks |
|---|---|
| The `npm` command itself | Size of `npm/lib/cli.js` for Homebrew, nvm, volta, fnm, asdf and nodenv installs. |
| Hidden folders | Staging folders such as `~/.node_module`, and `node_modules` inside hidden folders. |
| Login and background items | LaunchAgents and LaunchDaemons that start node, npx, a decoder or a download; library injection; cron jobs. |
| Shell startup files | `NODE_OPTIONS=--require`, injected libraries, an alias that replaces `sudo`; the same variables set for the login session. |
| Python startup | `.pth` files whose import line decodes or downloads code. Python runs them on every start. |
| SSH | Keys allowed to log in, scripts that run on login, commands in `~/.ssh/config`. |
| Running now | Payload processes, and `node` started with very long inline code. |
| Build runners | A Mac that is registered as a CI runner and takes jobs from outside. |

**You.** After an infection, reinstall from scratch. Do not use Migration Assistant, Time
Machine or any backup of the infected machine. That is how this one survived a wipe.

## 5. Steal

### Tokens and CI secrets
**How it works.** The payload reads npm, GitHub and cloud tokens from the machine, or a changed
workflow prints every repository secret into a log.

**StayClean.** Reports workflows that read all secrets at once (`toJSON(secrets)`), pipe a
download into a shell, run on `pull_request_target` or on a self-hosted runner, and plain-text
credentials in git settings.

### Redirected traffic
**How it works.** A changed hosts file, a system proxy, an extra trusted certificate or a
configuration profile lets someone else answer for `registry.npmjs.org` or `github.com`.
`strict-ssl=false` in npm or `http.sslVerify=false` in git does the same with less effort.

**StayClean.** Reports package registries or GitHub in the hosts file, system proxies and proxy
scripts, certificates added as trusted, configuration profiles, registries that are not the
official ones, and switched-off certificate checks.

### Weakened protection
**StayClean.** Reports FileVault, the firewall, System Integrity Protection, Gatekeeper and
automatic security updates when they are off, and whether an outbound firewall is present.

## New campaigns

A campaign is a JSON file: text markers, file names, staging folders and compromised releases.
Put it in `~/.stayclean/indicators.d/` and the scanner uses it on the next run, with no code
change. `stayclean selftest` then plants a sample of each new indicator and shows that it is
found. See [indicators.md](indicators.md).

## What StayClean does not cover

- **Attacks it has never seen that use none of the tricks above.** A clean result means "none
  of the known signs", not "nothing can be wrong".
- **Compiled malware.** It reads text: scripts, configs, package files. It is not an antivirus.
- **Typosquatting and brand-new malicious packages** that are not yet on a campaign list.
- **A compromised operating system or firmware.** A scanner that runs on a machine can be lied
  to by that machine.
- **Windows, as an app.** Windows has a PowerShell scanner with the original checks today. A
  Windows app with the full engine is planned.

Found something it misses? See [SECURITY.md](../SECURITY.md).
