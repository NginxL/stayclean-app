import Foundation

extension IndicatorSet {
    /// Campaigns that ship with the scanner.
    ///
    /// Content strings are written in two halves so that this file, and any build of it,
    /// does not match its own search. Only strings and names that the public write-ups
    /// agree on are listed; anything that also appears in clean software is left out.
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
                "global.i='8" + "-",
                "global.o='8" + "-",
                "global['e" + "']='",
                "global['_V" + "']='8-",
                "global['!" + "']='8-",
                "C2605" + "21A",
                "RS2606" + "05"
            ],
            homePaths: [".node_module", ".node_modules"],
            processPatterns: [
                "global\\.[io]='8" + "-",
                "global\\['e'\\]=",
                "global\\['(_V|!)'\\]='8" + "-"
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
                "shai-hulud" + "-workflow.yml",
                "Shai-Hulud" + " Migration",
                "bb8ca5f6-4175-45d2" + "-b042-fc9ebb8170b7"
            ],
            fileNames: ["shai-hulud" + "-workflow.yml"]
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
                "Sha1-Hulud: The" + " Second Coming",
                "SHA1" + "HULUD",
                "truffle" + "Secrets.json",
                "actions" + "Secrets.json"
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
            references: ["Aikido and Socket write-ups of the chalk/debug compromise, September 2025"],
            strings: [
                "checkethereum" + "w",
                "_0x11" + "2fa8"
            ]
        ),
        Campaign(
            id: "s1ngularity",
            name: "Nx \"s1ngularity\" token stealer",
            firstSeen: "2025-08",
            summary: "Malicious Nx releases ran a postinstall script that used local AI "
                + "command-line tools to hunt for secrets and uploaded them to public "
                + "repositories on the victim's own GitHub account.",
            references: ["Nx security advisory and Wiz Research write-up, August 2025"],
            strings: ["s1ngularity" + "-repository"]
        )
    ])
}
