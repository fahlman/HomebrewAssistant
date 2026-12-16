# Homebrew Assistant — Repository Instructions

Read the shared `AGENTS.md` first. These instructions apply to the Homebrew
Assistant app in `fahlman/HomebrewAssistant`.

## Purpose and ownership

- This SwiftUI macOS app prepares a user-selected SD card for Wii homebrew.
  App-owned workflow controllers coordinate selection, validation, preparation,
  and saving; views present that workflow.
- Public recipes are declarative metadata from the official verified catalog.
  Recipe authoring belongs in the separate Homebrew Assistant Recipes repository.
- Read `README.md`, `CONTRIBUTING.md`, and the specifications under
  `Homebrew Assistant/Docs/`: `Specification.md`, `Architecture.md`,
  `Workflow.md`, and `RecipeTrustModel.md`.

## Product constraints

- Restrict writes to the validated SD volume chosen by the user, using scoped
  access. Disk Arbitration metadata must identify the supported Secure Digital
  device; uncertain device identity, paths, or trust must fail closed.
- Do not format, erase, repartition, repair, or write to internal disks. Saving
  requires the user's explicit action; ejecting remains a user action.
- Do not add arbitrary recipe scripting, local untrusted recipe import, a Full
  Disk Access gate, or inspection of private TCC databases. The current README
  and the later scoped-access section of `CONTRIBUTING.md` describe this model;
  the earlier duplicated Full Disk Access guidance in that file is obsolete.
- Route preparation through the existing preparation service and workflow
  owners. Keep session-only selection, scoped access, downloads, and preparation
  state within the current session, as described in `CONTRIBUTING.md`.
- Preserve checksum verification, catalog trust, and archive/path containment.
  Wilbrand and HackMii preparation have app-owned workflows and focused tests.

## Project and verification

- Use `Homebrew Assistant.xcodeproj`, its shared `Homebrew Assistant` scheme,
  and `Homebrew Assistant.xctestplan`. Test targets are
  `Homebrew AssistantTests` and `Homebrew AssistantUITests`.
- Choose relevant existing workflow, disk validation, preparation, and
  localization tests. Use injected disk metadata and services for verification;
  do not make a real SD-card write part of an ordinary automated test.

### Choosing checks

Match the checks to the change ([AGENTS.md §4](../AGENTS.md#4-checking-your-work));
no check is required on every commit just because it exists. Nothing here asks
for the full suite on every commit.

- **Fast check.** For a change that touches no UI and no app behavior (build
  settings, toolchain, documentation-adjacent project files), run one clean build
  plus the unit tests only, once per commit, and reuse that result for the same
  commit:

  ```sh
  xcodebuild clean test -project "Homebrew Assistant.xcodeproj" \
    -scheme "Homebrew Assistant" -destination 'platform=macOS' \
    -only-testing:"Homebrew AssistantTests" -derivedDataPath DerivedData
  ```

  Keep `DerivedData` inside the task's own worktree, and record
  `xcodebuild -version` and `swift --version` with the result. A change that only
  edits documentation needs `git diff --check` and a read-through, not a build.
- **Unit tests, without the fast-check limits.** A change to behavior, models,
  controllers, preparation, disk validation or localization runs the same command
  plus any new tests for it, with the relevant existing tests named in the PR.
- **Full suite or UI tests.** Run `Homebrew AssistantUITests` (or the whole
  `Homebrew Assistant.xctestplan`) only when a change affects what the user sees
  or does: views, windows, menus, settings, navigation, accessibility,
  keyboard control, appearance, or app launch. Also run them before a release.
  Ask for them in the PR; don't run them for toolchain, build-setting or
  documentation changes.
- **Hands-off Mac.** UI tests and anything that opens windows, drives the
  screen or keyboard, or is timed need the Mac to be hands-off (nobody using it),
  so book a slot on [fahlman/AgentGuidelines#22](https://github.com/fahlman/AgentGuidelines/issues/22)
  first: post ACTIVE, re-read the list in a separate step, yield to any earlier or
  competing ACTIVE, and post RELEASED afterward. The unit tests above open the
  app briefly in the background, so run them in the slot the project coordinator
  gives, one run at a time. No test should write to a real SD card.

## Toolchain and platforms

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
