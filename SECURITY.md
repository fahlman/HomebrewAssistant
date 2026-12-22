# Security Policy

Homebrew Assistant is a safety-focused macOS utility that prepares removable SD cards for selected Wii homebrew workflows. Security issues may involve recipe trust, payload source validation, removable-storage safety, scoped filesystem access, staging, archive extraction, checksum/signature verification, signed recipe-index behavior, diagnostics, or final SD card writes.

This document describes public security posture and vulnerability reporting. Detailed recipe, payload, signed-index, archive-safety, internal workflow, source-policy, and key-handling rules live in [`RecipeTrustModel.md`](Homebrew%20Assistant/Docs/RecipeTrustModel.md).

## Supported Versions

Homebrew Assistant is in early development. Until the first public release, security reports should target the current `main` branch unless a release branch is explicitly documented.

After public releases begin, supported versions will be documented here.

## Reporting a Vulnerability

Please do not disclose security vulnerabilities publicly before they have been reviewed.

Report a suspected vulnerability privately with GitHub's [vulnerability report form](https://github.com/fahlman/HomebrewAssistant/security/advisories/new). You need a GitHub account. Please don't open a public issue for it.

When reporting, include as much detail as practical:

- A summary of the issue
- Steps to reproduce
- Affected files, features, or workflow steps
- Expected behavior
- Actual behavior
- Impact or possible exploit path
- Any proof-of-concept files or URLs, if safe to share privately
- macOS version and Homebrew Assistant version or commit

Please avoid including private signing keys, personal secrets, private user data, or unrelated sensitive files in reports.

## Security-Sensitive Areas

The following areas are especially important:

- User-selected SD card volume validation and rejection of non-Secure Digital media
- Scoped filesystem access to the user-selected SD card volume
- Homebrew Assistant Recipe Property List source validation
- Third-party Homebrew payload source validation
- Signed recipe-index verification
- Ed25519 public key and key identifier handling
- Private recipe-signing key handling
- SHA-256 checksum verification
- Archive extraction safety, including Zip Slip prevention
- Path traversal, absolute path, symlink, hard-link, and outside-destination rejection
- Temporary staging boundaries and cleanup
- Final SD card write and post-copy verification
- User-initiated eject behavior
- Diagnostic logging and privacy

## Out of Scope

The following are generally out of scope unless they lead to a concrete Homebrew Assistant vulnerability:

- Vulnerabilities in third-party homebrew projects themselves
- Issues requiring physical access to an unlocked Mac and full user control without bypassing any Homebrew Assistant trust checks
- Reports that depend on intentionally modifying the app source and rebuilding it as a different app
- Social engineering attacks unrelated to Homebrew Assistant behavior
- macOS vulnerabilities that do not involve Homebrew Assistant-specific handling

## Core Security Expectations

Homebrew Assistant must fail safe when trust, disk identity, scoped access, recipe metadata, payload source, checksum, signature, archive contents, or write results are ambiguous.

Homebrew Assistant must never:

- Require Full Disk Access for the preferred workflow.
- Inspect, depend on, mutate, reset, repair, or otherwise modify private macOS TCC database state.
- Format, erase, repartition, repair, or destructively modify disks.
- Modify internal disks.
- Execute arbitrary recipe scripts.
- Trust user-selected local recipes, drag-and-drop recipes, manually entered URLs, forks, mirrors, rehosts, or loose cached recipe files.
- Allow public recipes to add, replace, override, or modify built-in setup workflows such as Wilbrand or HackMii.
- Write recipe or prepared files directly to the SD card during individual preparation steps.
- Write outside app-controlled staging directories or the user-approved, validated SD card volume.
- Automatically eject the SD card.
- Store, log, bundle, or commit private recipe-signing keys.

## Recipe and Payload Trust

Public recipes are declarative Homebrew Assistant Property List files, not executable scripts and not Wii homebrew apps. They describe what should be added to a workflow and where referenced files should be staged on the SD card.

The app can't load public recipes yet. They are planned for version 1.2 in [`ROADMAP.md`](ROADMAP.md), and will load only through the verified Homebrew Assistant Recipes signed catalog. A public recipe file will be trusted only when:

1. The app has verified the signed index.
2. The recipe is listed in the verified index.
3. The recipe bytes match the SHA-256 checksum in the verified index.
4. The recipe schema is supported.
5. The app's source rules approve the recipe source and the payload source.

Loose cached recipes, bundled public recipe definitions, unsigned indexes, invalid signatures, mismatched checksums, alternate repositories, forks, mirrors, rehosts, manually entered URLs, drag-and-drop recipe files, and user-selected recipe files must be rejected.

Homebrew payload files are Wii homebrew apps and related files that run on a modified Wii. Public-recipe payloads are often ZIP archives hosted by non-affiliated or third-party upstream sources, often also on GitHub. Payload files referenced by public recipes are downloaded from each trusted public recipe’s declared approved upstream source and verified before extraction or staging.

Homebrew Assistant includes built-in setup workflows for selected third-party homebrew, such as Wilbrand and HackMii. The workflows are integrated into the app, but the third-party payload files are not owned by Homebrew Assistant and are not public recipes. When these workflows require third-party payload files, those files should be obtained from their original upstream sources and verified under explicit app-controlled trust rules.

Wilbrand and HackMii are built-in setup workflows for third-party homebrew. They may appear beside public recipes in Choose Homebrew, but Homebrew Assistant Recipes updates must never add, replace, override, or modify these workflows or their trust rules.

Detailed trust rules are defined in [`RecipeTrustModel.md`](Homebrew%20Assistant/Docs/RecipeTrustModel.md).

## Signing Keys

The public Ed25519 verification key and key identifier may be committed and compiled into Homebrew Assistant.

The private signing key must never be:

- Committed to Git
- Bundled with Homebrew Assistant
- Logged
- Stored in the app repository
- Stored in the app's source code
- Included in public test fixtures

If a private signing key is suspected to be compromised, public recipe trust must be considered compromised until the app rotates to a new public key and revokes trust in the compromised key.

## App Sandbox and Scoped Filesystem Access

Homebrew Assistant runs in App Sandbox, which stays on for version 1.0. Of the user's own files, the app requests access only to the files and volumes the user picks.

The app must work without Full Disk Access. The purpose of sandboxing is to limit filesystem access and help prevent accidental or malicious writes outside app-controlled directories and the user-approved, validated SD card volume.

Version 1.0 must handle SD card access and writing like this:

1. The user selects the intended mounted SD card volume once through a system access flow.
2. macOS grants scoped access to that selected volume.
3. `ScopedAccessManager.swift` manages start/stop access for the selected volume during the active workflow session.
4. The app validates that exact selected mounted volume using Disk Arbitration metadata.
5. The workflow proceeds only when the selected volume is confirmed as Secure Digital and writable.
6. Files are written only to that approved volume, and only after the user chooses to write them.

Sandboxing must not weaken required safety checks. If sandbox constraints interfere with Secure Digital validation, final writes, verification, or eject behavior, the app should redesign the access flow or use appropriate macOS security-scoped access where safe. It must not request broad access instead.

To keep that access narrow:

- Keep staging inside app-controlled temporary or application-support directories.
- Use controlled file pickers for user-selected files.
- Use a sandbox-compatible user selection flow for the intended SD card volume, then validate that exact selected volume with Disk Arbitration before enabling writes.
- Avoid arbitrary path input.
- Avoid shell commands or command-line fallbacks unless a future implementation review explicitly proves that a required task cannot be done safely with native APIs.
- Route scoped access through `ScopedAccessManager.swift`.
- Route SD card writes through one service.
- Keep filesystem access centralized and auditable.

## Disk Safety

A selected SD-card volume must be accepted only when native macOS Disk Arbitration metadata for that exact selected mounted volume reports the protocol name exactly as:

```text
Secure Digital
```

Removable, ejectable, external, or writable traits may support diagnostics but are not sufficient by themselves.

The preferred selection model is user selection followed by app validation: the user identifies the intended mounted SD card volume through a sandbox-compatible access flow, and Homebrew Assistant confirms that the selected volume is eligible before enabling progression or writes.

The app must not trust a volume merely because the user selected it. Selection grants scoped filesystem access; Disk Arbitration validation determines eligibility.

Homebrew Assistant must never perform destructive disk operations. Disk Utility is the appropriate tool for formatting, erasing, repartitioning, or repairing disks.

## Archive Extraction and Zip Slip

Homebrew Assistant downloads and extracts archive files, so archive extraction must treat every archive as potentially hostile until validated.

Archive extraction must prevent Zip Slip and related archive traversal attacks. Every extracted file’s final resolved destination must remain inside the intended session staging directory.

Archive extraction must reject entries that include or resolve to:

- `..` path traversal
- Absolute paths
- Symlinks
- Hard links
- Paths that normalize outside the extraction destination
- Unsafe or ambiguous path components
- Malformed archive entries that cannot be safely classified

Sandboxing is defense in depth, not the primary Zip Slip defense. Archive validation and path containment checks must still be enforced before writing extracted files.

## Diagnostics and Privacy

Diagnostics should support user-actionable troubleshooting while avoiding unnecessary personal data, secrets, private keys, private file contents, and full user paths unless clearly required for troubleshooting.

Security-sensitive diagnostic events include:

- Scoped-access status changes
- User-selected SD volume validation results
- Validation failures
- Recipe parsing errors
- Signed recipe index verification failures
- Source-policy rejections
- Download failures
- Checksum failures
- Extraction failures
- Write progress and failures
- Verification results
- Eject outcomes

## Disclosure and Fix Process

Security reports will be reviewed as quickly as practical. Confirmed issues will be prioritized according to impact, exploitability, and risk to user data, removable media, recipe trust, or signing infrastructure.

Fixes should include tests or documented verification steps when possible.

Public disclosure should wait until a fix or mitigation is available, unless the issue is already public or active exploitation requires a different response.
