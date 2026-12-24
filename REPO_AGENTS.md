# Homebrew Assistant — Repository Instructions

Read the shared `AGENTS.md` first. These instructions apply to the Homebrew
Assistant app in `fahlman/HomebrewAssistant`.

## Purpose

- This SwiftUI macOS app prepares a user-selected SD card for Wii homebrew.
  App-owned workflow controllers coordinate selection, validation, preparation,
  and saving; views present that workflow.
- Public recipes are declarative metadata from the official verified catalog.
  Recipe authoring belongs in the separate Homebrew Assistant Recipes repository.
- Read `README.md`, `CONTRIBUTING.md`, and the specifications under
  `Homebrew Assistant/Docs/`: `Specification.md`, `Architecture.md`,
  `Workflow.md`, and `RecipeTrustModel.md`.

## Toolchain

Settings inspected on 2026-12-15 in `Homebrew Assistant.xcodeproj/project.pbxproj`.

- Selected local tools: Xcode 27.3 (`27C47`), Apple Swift 6.4.4
  (`swiftlang-6.4.4.3.6`). These exact versions are not pinned by the project.
- Swift language mode: 6.0 (`SWIFT_VERSION`) for all Swift targets.
- SDK: `SDKROOT = macosx`, with no SDK version pin; the selected macOS SDK is 27.3.
- Deployment targets: macOS 27.3 for the app and both test targets (raised from
  27.0 on 2026-12-15).

The selected local tools are a dated snapshot. Existing project settings describe
current configuration; they do not override the shared latest-stable policy.
Handle upgrades as separate tasks.

## Commands

- Use `Homebrew Assistant.xcodeproj`, its shared `Homebrew Assistant` scheme,
  and `Homebrew Assistant.xctestplan`. Test targets are
  `Homebrew AssistantTests` and `Homebrew AssistantUITests`.
- **Protect the app's saved files until
  [#96](https://github.com/fahlman/HomebrewAssistant/issues/96) is fixed.** Two
  tests in `HomebrewDashboardControllerTests` replace the Wilbrand ZIP saved in
  the app, and its extracted files, on the Mac that runs them. Before any run that
  includes the unit tests, the full suite too:
  1. **Skip the whole suite** with
     `-skip-testing:"Homebrew AssistantTests/HomebrewDashboardControllerTests"`.
     Don't add `-only-testing:"Homebrew AssistantTests"`, because Xcode gives it
     precedence over the skip. Naming other suites with `-only-testing` is fine.
  2. **Confirm the selection** before a command's first use, and again after its
     test options, the test suites, the test plan, or the toolchain change. Add
     `-enumerate-tests -test-enumeration-style flat` to the exact command, and
     Xcode lists the tests without running them. It still builds, so it needs Mac
     time like any other run. The intended tests must be listed, the whole skipped
     suite must be absent, and the UI tests must be there only if the run is meant
     to include them.
  3. **Stop, run nothing, and escalate to the project coordinator** if the
     selection can't be confirmed or the work needs the skipped suite. Approval
     alone doesn't make that suite safe to run.

  Report the confirmed selection and the skipped suite with the result. The change
  that fixes #96 removes this rule and the skip in the command below.
- **Unit tests,** once the selection is confirmed as above:

  ```sh
  xcodebuild clean test -project "Homebrew Assistant.xcodeproj" \
    -scheme "Homebrew Assistant" -destination 'platform=macOS' \
    -skip-testing:"Homebrew AssistantUITests" \
    -skip-testing:"Homebrew AssistantTests/HomebrewDashboardControllerTests" \
    -derivedDataPath DerivedData
  ```

  Keep `DerivedData` inside the task's own worktree.
- **UI tests,** with Ryan at the Mac, because macOS may ask for a password:

  ```sh
  xcodebuild test -project "Homebrew Assistant.xcodeproj" \
    -scheme "Homebrew Assistant" -destination 'platform=macOS' \
    -parallel-testing-enabled NO \
    -only-testing:"Homebrew AssistantUITests" \
    -derivedDataPath DerivedData
  ```

  This selects the UI tests only, so none of the unit tests, and none of the suite
  from #96, run with it. The app must not be open already, because the test closes
  a running copy.
- **Launch:** no script or launch check exists.
- **Release:** the steps are in [`Docs/Releasing.md`](Docs/Releasing.md). Read it
  before any release work.

## Checks

- Choose relevant existing workflow, disk validation, preparation, and
  localization tests. Use injected disk metadata and services for verification;
  do not make a real SD-card write part of an ordinary automated test.

Match the checks to the change, as
[shared §4](https://github.com/fahlman/AgentGuidelines/blob/main/guides/AGENTS.md#4-checking-your-work)
says. No check is required on every commit just because it exists, and nothing
here asks for the full suite on every commit.

- **Fast check.** For a change that cannot affect app behavior or what the user
  sees or does (build settings, toolchain, project metadata), run one clean build
  plus the unit tests only, with the unit-test command [above](#commands). A change
  that only edits documentation needs `git diff --check <base> <head>` on the
  committed change and a read-through, not a build.
- **Reusing a result.** A passing result covers a later run only for the same
  commit, settings, toolchain, and resolved dependencies. The project's tracked
  `Package.resolved` pins Sparkle and ZIPFoundation, so a commit fixes their
  versions. After a run, check with `git status` that the file is unchanged,
  since Xcode rewrites it when it resolves anything else. Update a pin only in
  its own change. Record the Xcode and Swift versions
  (`xcodebuild -version`, `swift --version`) and the resolved Sparkle and
  ZIPFoundation versions with every result. Rerun when any of these changes or
  after a failure's fix. A passing full test plan that includes
  `Homebrew AssistantTests` counts as the unit-test requirement; don't run the
  unit tests again.
- **Unit tests beyond the fast check.** A change to behavior, models,
  controllers, preparation, disk validation, or localization runs the same
  command plus any new tests for it, and the PR names the relevant existing tests.
- **UI tests.** Run `Homebrew AssistantUITests` when
  [shared §4](https://github.com/fahlman/AgentGuidelines/blob/main/guides/AGENTS.md#4-checking-your-work)
  says to run UI tests. This project adds no other times, and nothing runs them
  automatically: there is no check script or hook, and the GitHub build runs no test.
  - The one existing UI test only launches the app and checks Quit and Next, so when the
    change touches another interaction, also cover that interaction (add or extend a
    test, or say what was checked by hand).
  - A build-setting or toolchain change follows the same rule. The unit tests start the
    app, so they already show that it still starts, but they don't check its window.
- **Mac time.** The Mac is shared, so follow
  [Measurements and shared Macs](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/measurements-and-shared-macs.md).
  - **Light runs** need no time grant. That guide defines them: 15 minutes or less,
    not timed, not using the screen, and not needing Ryan. A Claude session starts
    one itself, by the guide's steps for a light run. In this project, only checks
    that don't start the app can qualify, such as `xcodebuild build` and
    `xcodebuild build-for-testing`.
  - **Every other run** needs a time granted by Claude's cross-project manager and
    relayed by the project coordinator; don't schedule your own. That covers timed,
    exclusive, screen, and Ryan-present runs, and anything unclear.
  - **All of this project's tests are screen runs.** The unit tests use the app as
    their test host (`TEST_HOST`), so the app appears on screen while they run. Say
    so in the request.
  - Tests, anything else that opens windows or drives the screen or keyboard, and
    any timed run also need the Mac hands-off (nobody using it).
  - **For every run**, the operator follows the shared-Mac reservation list, which the
    installed measurements guide names: read the full list and queued jobs, post
    ACTIVE, re-read the list in a separate step, yield to any earlier or competing
    ACTIVE, run one at a time, and post RELEASED after every worker has stopped.
  - No test writes to a real SD card.
- **GitHub compiles each pull request.** `.github/workflows/build.yml` compiles the
  app and its tests on GitHub's standard `xcode-27` Mac, which is free while this
  repository is public. It runs no test, because that Mac's macOS is older than the app
  needs, so it doesn't replace any check above. GitHub doesn't always have a free Mac.
  A build that says "The job was not acquired by Runner" never started, so it says
  nothing about the change. Ryan approved this job on 2026-12-22. A
  larger runner costs money, and so could this one if the repository became private. A
  toolchain upgrade also changes the Xcode path and build number in that file.

## Modules

- The project has one app target and two test targets. `Homebrew Assistant/` holds
  the app's layers: `App`, `Core`, `Models`, `Services`, `Views`, and `Resources`.
- `Homebrew Assistant/Docs/Architecture.md` says what each layer is responsible for
  and which may depend on which.
- Packages: Sparkle, for updates, which is linked but not used by any code yet, and
  ZIPFoundation, for ZIP files.

## Tools

These are the tools that the commands here and in `Docs/Releasing.md` need, where each
one was on this Mac on 2026-12-21, and how to get it back. Ryan does any recovery
step that needs an administrator password, a license or terms prompt, his Apple ID,
or a GitHub sign-in; agents never enter those.

| Tool | Where it is | If it goes missing |
| --- | --- | --- |
| Xcode 27.3: `xcodebuild`, `swift`, and `xcrun` and its tools (`xcresulttool`) | `/Applications/Xcode.app`, from the Mac App Store. `xcode-select -p` prints `/Applications/Xcode.app/Contents/Developer`. The commands in `/usr/bin` run that copy. | Ryan reinstalls Xcode from the Mac App Store, opens it once so it installs its components, and selects it with `xcode-select`. Then check that `xcodebuild -version` matches the version above. If the App Store has a newer release, that is an upgrade task of its own. |
| Git | `/usr/bin/git`, which runs the selected Xcode's Git | It returns with Xcode. |
| Sparkle and ZIPFoundation | Public GitHub repositories, at the versions in the tracked `Package.resolved`. A build puts its copies in `SourcePackages` inside its own `DerivedData`. | Xcode downloads them again on the next build. If `Package.resolved` is missing or changed, restore it from Git. Never change a pin or switch to a local copy to get around a failed download. |
| Sparkle's release tools: `generate_keys`, `generate_appcast`, and `sign_update` | `SourcePackages/artifacts/sparkle/Sparkle/bin` inside a build's own `DerivedData` | They return with Sparkle on the next build, at the pinned version. |
| Development signing, for the app that hosts the tests | Automatic signing for the project's team, with an Apple Development certificate in the login keychain | Ryan signs in to his Apple ID in Xcode's Accounts settings, and automatic signing restores the certificate. |
| Release signing and packaging: `notarytool`, `stapler`, `codesign`, `spctl`, `ditto`, `shasum`, `plutil`, `xmllint` | The first two come with the selected Xcode and run through `xcrun`. `spctl` is in `/usr/sbin`, and the rest are in `/usr/bin`. | The first two return with Xcode. The others are part of macOS, so Ryan updates or reinstalls macOS. |
| GitHub CLI (`gh`), for the shared-Mac list and pull requests | `/opt/local/bin/gh`, installed with MacPorts | Ryan runs `sudo port install gh`, and signs in with `gh auth login` if it asks. |

## Releases

[`Docs/Releasing.md`](Docs/Releasing.md) has the release steps.

**Approval:** no release process is approved, and nothing has been released. Ryan
approves publishing each release, naming its version and commit. This written hold binds
even though no switch enforces it yet.

**Tags:** `v<major>.<minor>.<patch>`, such as `v1.0.0`, which is `v` and the app's
version. There are no tags yet. The repository's tag ruleset stops any tag from being
moved or deleted, and sets no naming pattern.

**Paths that can publish:**

| Path | Switch |
| --- | --- |
| A GitHub release or tag. Anyone with write access can publish one by hand or with `gh`, and this public repository makes the download public too. | None yet |
| The update feed, and any page that offers the app. Neither exists yet. Any way of changing them, such as a merge that deploys a website, will be a path. Ryan chose GitHub for downloads and updates on 2026-12-21, but the feed's exact address isn't chosen. Add each path here once it is. | None yet |
| Automatic jobs. The pull request build can't publish: it can only read the repository and has no secrets. No other was found in the places inspected below. | None yet |

Inspected on 2026-12-21: this repository's workflows, environments, webhooks, deploy
keys, and scripts; and, on this Mac, its `launchd` and `cron` jobs, the Claude app's
scheduled tasks, and Codex's automations folder. Cloud schedules, other Macs, and other
accounts were **not** inspected.

**The planned switch:** any open issue here with both the `release` and `hold` labels
stops every path above. To set it, add both labels to an issue that says why and what
ends the hold. It works only once a publishing script reads it before each write and
stops when it can't tell. Building that script is release work and needs Ryan's task.
**Until it exists, nothing is published,** and no check by hand replaces it.

**Before relying on a hold,** without running a release:

1. List the paths again, including schedules outside GitHub and anything that can change
   the feed or its page.
2. For each path, check that its switch is set and that whatever publishes there reads
   it. This lists the open holds. An empty list approves nothing, and a hold written
   anywhere else still binds:

   ```sh
   gh issue list --repo fahlman/HomebrewAssistant --state open --label release --label hold
   ```

3. Look for draft releases, queued or running jobs, and any run already past its check. A
   switch can't stop those.
4. If a path can publish on its own, or a run is already past its check, tell Ryan
   through the project coordinator right away, and don't count on the hold for it.

## Project rules

- Restrict writes to the validated SD volume chosen by the user, using scoped
  access. Disk Arbitration metadata must identify the supported Secure Digital
  device; uncertain device identity, paths, or trust must fail closed.
- Do not format, erase, repartition, repair, or write to internal disks. Saving
  requires the user's explicit action; ejecting remains a user action.
- Do not add arbitrary recipe scripting, local untrusted recipe import, a Full
  Disk Access gate, or inspection of private TCC databases. `README.md`,
  `SECURITY.md`, and the scoped-access section of `CONTRIBUTING.md` describe this
  model.
- Route preparation through the existing preparation service and workflow
  owners. Keep session-only selection, scoped access, downloads, and preparation
  state within the current session, as described in `CONTRIBUTING.md`.
- Preserve checksum verification, catalog trust, and archive/path containment.
  Wilbrand and HackMii preparation have app-owned workflows and focused tests.
