# Homebrew Assistant

Homebrew Assistant is a native macOS SwiftUI app for safely preparing a removable SD card for selected Wii homebrew workflows.

The app helps users choose a validated SD card, select the homebrew they want to add, complete any required setup such as Wilbrand, then download, save, and verify selected homebrew from a single dashboard.

## Project Status

Homebrew Assistant is in early development. The codebase is being built from project documentation, focused file-purpose contracts, and safety-first workflow rules.

## What It Does

At a high level, Homebrew Assistant guides users through:

1. Selecting an SD card volume.
2. Choosing the homebrew they want to add.
3. Completing required setup for homebrew that needs user-provided files, such as Wilbrand.
4. Downloading, saving, and verifying selected homebrew from the Choose Homebrew dashboard.
5. Ejecting the SD card when the user chooses to do so.

There is no Full Disk Access gate in the preferred workflow. The app uses sandbox-friendly scoped filesystem access for the SD card volume the user chooses, then validates that selected volume as Secure Digital media before enabling writes.

## Key Principles

- Native macOS app targeting macOS 27.3 or later.
- SwiftUI-first interface with native macOS APIs preferred.
- No broad Full Disk Access requirement for the preferred workflow.
- No TCC database inspection.
- No shell commands or command-line fallbacks unless a future implementation review explicitly proves that a required task cannot be done safely with native APIs.
- No disk formatting, erasing, repartitioning, repairing, or destructive disk operations.
- Real SD-card detection is based on Disk Arbitration reporting the protocol name `Secure Digital`.
- Downloads, imports, extraction, validation, saving, and verification are reflected as state on the selected homebrew cards.
- Files are copied to the selected, validated SD card only after the user explicitly chooses to save selected homebrew.
- Public recipes are declarative instructions, not executable scripts.
- Public recipes are Homebrew Assistant Property List files, not Wii homebrew apps.
- Homebrew refers to Wii homebrew apps and related files that run on a modified Wii.
- Homebrew payloads referenced by recipes may be ZIP archives hosted by non-affiliated or third-party upstream sources, often also on GitHub.
- Public recipes are planned for version 1.2 and will load only through the verified Homebrew Assistant Recipes signed catalog. The app can't load them yet.
- Wilbrand remains a special setup workflow because it requires the user to generate and provide a console-specific exploit file.
- HackMii is represented as bundled homebrew metadata in the Choose Homebrew dashboard.
- Ambiguous disk, scoped-access, recipe, source, archive, signature, or verification state fails safe.

## Documentation

Project documentation lives in `Homebrew Assistant/Docs/`:

- [`Docs/Specification.md`](Homebrew%20Assistant/Docs/Specification.md) — product goals, non-goals, major design decisions, and documentation sources of truth
- [`Docs/Architecture.md`](Homebrew%20Assistant/Docs/Architecture.md) — file responsibilities, dependency direction, and responsibility boundaries
- [`Docs/Workflow.md`](Homebrew%20Assistant/Docs/Workflow.md) — generated workflow behavior, step behavior, button behavior, retry behavior, and session state
- [`Docs/RecipeTrustModel.md`](Homebrew%20Assistant/Docs/RecipeTrustModel.md) — recipe, payload, signed-index, archive-safety, internal workflow, source-policy, and key-handling rules

Public security posture and vulnerability reporting are documented in `SECURITY.md`.

Contributor expectations and pull request guidance are documented in `CONTRIBUTING.md`.

## Development Notes

The app should feel like a native macOS utility: calm, clear, opinionated, and difficult to misuse.

When in doubt, Homebrew Assistant should fail safe rather than guess.
