import Foundation

/// Joins the halves of an indicator when the program runs.
///
/// Indicators are written in two halves so that neither this file nor a compiled
/// copy of the scanner contains them whole. Otherwise the scanner would report its
/// own source and its own binaries. Not inlined, so the compiler cannot join them early.
@inline(never)
private func split(_ halves: String...) -> String {
    halves.joined()
}

extension IndicatorSet {
    /// Campaigns that ship with the scanner.
    ///
    /// Only strings and names that the public write-ups agree on are listed; anything
    /// that also appears in clean software is left out.
    public static let builtIn = IndicatorSet(campaigns: [
        Campaign(
            id: "padded-build-config",
            name: "Padded build-config backdoor",
            firstSeen: "2026-09",
            summary: "A loader appended to a project's build config (babel, postcss, next, "
                + "tailwind and others) and to the npm CLI, pushed off-screen by hundreds of "
                + "spaces. It runs on every install and build.",
            references: ["stayclean incident notes, September 2026"],
            strings: [
                split("global.i='8", "-"),
                split("global.o='8", "-"),
                split("global['e", "']='"),
                split("global['_V", "']='8-"),
                split("global['!", "']='8-"),
                split("C2605", "21A"),
                split("RS2606", "05")
            ],
            homePaths: [".node_module", ".node_modules"],
            processPatterns: [
                split("global\\.[io]='8", "-"),
                "global\\['e'\\]=",
                split("global\\['(_V|!)'\\]='8", "-")
            ]
        ),
        Campaign(
            id: "shai-hulud",
            name: "Shai-Hulud npm worm",
            firstSeen: "2025-09",
            summary: "A self-spreading npm worm. A postinstall script steals npm, GitHub and "
                + "cloud tokens, publishes them to a public repository and republishes the "
                + "victim's own packages with the worm inside.",
            references: [
                "CISA alert on the widespread npm supply-chain compromise, September 2025",
                "StepSecurity and Socket write-ups of the Shai-Hulud worm, September 2025"
            ],
            strings: [
                split("shai-hulud", "-workflow.yml"),
                split("Shai-Hulud", " Migration"),
                split("bb8ca5f6-4175-45d2", "-b042-fc9ebb8170b7")
            ],
            fileNames: [split("shai-hulud", "-workflow.yml")]
        ),
        Campaign(
            id: "shai-hulud-2",
            name: "Shai-Hulud 2.0 (\"The Second Coming\")",
            firstSeen: "2025-11",
            summary: "Second wave of the worm. It runs at preinstall through a fake Bun "
                + "installer, registers the machine as a GitHub self-hosted runner and wipes "
                + "the home folder when it cannot spread.",
            references: [
                "Wiz Research and Aikido write-ups of Shai-Hulud 2.0, November 2025"
            ],
            strings: [
                split("Sha1-Hulud: The", " Second Coming"),
                split("SHA1", "HULUD"),
                split("truffle", "Secrets.json"),
                split("actions", "Secrets.json")
            ],
            fileNames: ["setup_bun.js", "bun_environment.js", "formatter_123456789.yml"],
            homePaths: [".truffler-cache"]
        ),
        Campaign(
            id: "npm-wallet-clipper",
            name: "chalk and debug wallet clipper",
            firstSeen: "2025-09",
            summary: "Widely used npm packages (chalk, debug and others) were republished from "
                + "a phished maintainer account with code that rewrites cryptocurrency "
                + "addresses in web pages.",
            references: [
                "Aikido and Socket write-ups of the chalk/debug compromise, September 2025",
                "Wiz Research list of affected versions, September 2025"
            ],
            strings: [
                split("checkethereum", "w"),
                split("_0x11", "2fa8")
            ],
            packages: [
                "debug@4.4.2", "chalk@5.6.1", "ansi-styles@6.2.2", "ansi-regex@6.2.1",
                "strip-ansi@7.1.1", "supports-color@10.2.1"
            ]
        ),
        Campaign(
            id: "s1ngularity",
            name: "Nx \"s1ngularity\" token stealer",
            firstSeen: "2025-08",
            summary: "Malicious Nx releases ran a postinstall script that used local AI "
                + "command-line tools to hunt for secrets and uploaded them to public "
                + "repositories on the victim's own GitHub account.",
            references: ["Nx security advisory GHSA-cxm3-wv7p-598c and Wiz Research write-up, August 2025"],
            strings: [split("s1ngularity", "-repository")],
            packages: [
                "nx@20.9.0", "nx@20.10.0", "nx@20.11.0", "nx@20.12.0",
                "nx@21.5.0", "nx@21.6.0", "nx@21.7.0", "nx@21.8.0",
                "@nx/devkit@20.9.0", "@nx/devkit@21.5.0", "@nx/js@20.9.0", "@nx/js@21.5.0",
                "@nx/workspace@20.9.0", "@nx/workspace@21.5.0", "@nx/node@20.9.0", "@nx/node@21.5.0",
                "@nx/eslint@21.5.0", "@nx/key@3.2.0", "@nx/enterprise-cloud@3.2.0"
            ]
        ),
        Campaign(
            id: "ua-parser-js-2021",
            name: "ua-parser-js account takeover",
            firstSeen: "2021-10",
            summary: "The maintainer's npm account was compromised and three releases "
                + "installed a password stealer and a cryptocurrency miner.",
            references: [
                "https://github.com/faisalman/ua-parser-js/issues/536"
            ],
            packages: [
                "ua-parser-js@0.7.29", "ua-parser-js@0.8.0", "ua-parser-js@1.0.0"
            ]
        )
    ])
}
