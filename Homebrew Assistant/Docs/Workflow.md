# Workflow

Homebrew Assistant uses one window to select an SD card and prepare homebrew. The dashboard keeps selection, downloading, writing, verification and results together.

This document is the source of truth for user-visible workflow behavior: step order, screen behavior, button behavior, sidebar behavior, retry behavior, and session state. File ownership belongs in `Architecture.md`; recipe trust and signing rules belong in `RecipeTrustModel.md`.

The workflow must avoid hidden side effects. The app should not scan, download, write, delete, eject, open external tools, or change device state without clear UI state and user intent.

## Workflow Overview

The sidebar has two fixed entries.

1. SD Card Selection validates the selected card and enables Next.
2. Choose Homebrew shows all item cards and the current action. The user stays here through verification and completion.

There is no Full Disk Access step. Homebrew Assistant does not prompt the user to open System Settings for broad disk access. The user grants access only to the SD card volume they choose through the normal macOS selection flow.

## Layout Model

Homebrew Assistant uses a native macOS sidebar/detail layout.

- The left sidebar lists both entries and communicates each step’s state.
- The right detail pane shows the selected step content.
- A bottom navigation bar provides step-specific actions.
- SD Card Selection starts the workflow and may offer Quit in the lower-left if appropriate.
- Choose Homebrew uses Back in the lower-left.
- Lower-right buttons are step-specific.

Step state must be communicated through text, SF Symbols, layout, and accessibility labels, not color alone.

## Button Rules

Non-passive or risky actions are never default buttons.

Examples of non-default actions:

- Choose SD Card…
- Open Browser
- Choose File…
- Download
- Retry Catalog Load
- Open Disk Utility
- Write
- Eject
- Continue from destructive-warning dialogs

Next appears only on SD Card Selection. Choose Homebrew shows the applicable action such as Download or Write & Verify. Writing requires a separate click. During a write the dashboard offers Cancel and locks selection and navigation. A verified result offers Start Over.

## Step States

Workflow state should distinguish concepts such as:

- Unavailable
- Not started
- In progress
- Preparing
- Prepared
- Completed
- Failed

Do not collapse visibility, requiredness, reachability, completion, and availability into a single ambiguous concept.

Unavailable steps are not permission gates. Progression is enabled when the required state for the next action exists.

## 1. SD Card Selection

SD Card Selection is the first normal workflow step.

The preferred flow is user selection followed by app validation. The user selects the intended mounted SD card volume once through a sandbox-compatible system access flow. Homebrew Assistant receives scoped access to that selected volume and then validates that exact selected mounted volume using native Disk Arbitration metadata before enabling preparation or writes.

A selected volume is accepted only when Disk Arbitration reports its protocol name exactly as:

```text
Secure Digital
```

Selection grants scoped filesystem access. Disk Arbitration validation determines eligibility.

This step:

- Provides Choose SD Card… as the primary non-default action.
- May provide Open Disk Utility for formatting, erasing, partitioning, or repair outside Homebrew Assistant.
- Keeps progression unavailable until the user-selected volume is validated as a writable Secure Digital card.
- Shows clear validation results and user-actionable errors.

The app must reject generic USB drives, external SSDs, internal disks, disk images, network volumes, and ambiguous devices whose Secure Digital identity cannot be confirmed.

The app must not trust a volume merely because the user selected it. If the selected volume is not confirmed as Secure Digital, the app should show a clear explanation and keep progression unavailable.

Non-FAT32 SD cards are not formatted by Homebrew Assistant. The app may guide the user to Disk Utility with clear warning text.

## 2. Choose Homebrew

Choose Homebrew lets the user decide what to prepare.

The list combines two sources:

- App-owned internal workflows, such as Wilbrand and HackMii.
- Public recipes loaded from the verified Homebrew Assistant Recipes catalog.

Wilbrand and HackMii may appear alongside public recipe choices, but they remain app-owned internal workflows controlled by bundled Homebrew Assistant app code. They are not public recipes and cannot be modified by Homebrew Assistant Recipes updates.

Public recipes appear only after the signed Homebrew Assistant Recipes catalog has been loaded and verified.

If the public recipe catalog is unavailable, invalid, or empty:

- Internal workflows remain available.
- The public recipe area shows an actionable unavailable state.
- The user may retry catalog loading.
- The user may continue with internal workflows only if at least one internal workflow is selected.

The app should not show unverified public recipes as selectable.

Selection takes effect immediately. Category filters change visibility only.

Deselecting an item cancels its preparation and removes its files and metadata from the session.

### Preparing selected items

Preparation happens in app-controlled staging. No files are written to the SD card during preparation.

Preparation may involve:

- Opening an approved browser page
- Selecting a generated file through a controlled macOS file picker
- Downloading an approved payload
- Verifying checksums
- Extracting archives with path-containment checks
- Rejecting unsafe archive entries
- Staging prepared files
- Recording file paths, sizes and checksums for the dashboard

Preparation is coordinated by the dashboard preparation executor. Views should present state and user intent; they should not manually sequence download, checksum, extraction, and staging.

### Wilbrand Preparation

Wilbrand is an optional app-owned internal workflow item.

Wilbrand does not provide a direct Download button in 1.0 because the user must visit the approved Wilbrand webpage and enter Wii-specific information to generate a custom exploit archive.

The Wilbrand card handles user-provided archives.

- Provides a non-default Open Browser button for the approved Wilbrand generation page.
- Lets the user enter the Wii MAC address, target message date, and Wii System Menu version in the browser.
- Enables a non-default Choose File… button after the browser handoff so the user can load the generated ZIP into Homebrew Assistant.
- Uses a controlled macOS file picker for the generated archive.
- Does not allow drag-and-drop file intake.
- Validates the selected archive for expected Wilbrand output shape.
- Rejects unsafe paths, symlinks, hard links, absolute paths, and traversal attempts during validation/extraction.
- Stages the validated result in app-controlled staging.
- Makes its validated ZIP contents available through the info button.

Imported archives are available for inspection only.

### HackMii Preparation

HackMii is an optional app-owned internal/bootstrap workflow item.

The HackMii card handles the approved download.

- Presents the approved HackMii source and instructions.
- Provides a non-default Download action when applicable.
- Downloads only from the app-approved HackMii source.
- Verifies expected files and checksums when available.
- Stages downloaded and verified content only.
- Shows the prepared status and ZIP info button after successful preparation.

Writing requires an explicit Write & Verify action.

### Public Recipe Preparation

Public recipe cards require verified public recipe metadata.

Each public recipe card presents the preparation workflow.

- Presents localized recipe title, summary, instructions, warnings, and status.
- Provides a non-default Download action when applicable.
- Downloads only from the recipe’s approved upstream source.
- Verifies downloaded content against trusted metadata.
- Extracts archives safely when required.
- Stages prepared files in the active session directory.
- Shows the prepared status and ZIP info button after successful preparation.

Public recipe cards must not execute arbitrary scripts, request user-selected local files, declare browser actions, or perform internal/bootstrap behavior.

### ZIP details

Each prepared ZIP has an optional **ⓘ** button. Its popover lists validated regular files by relative path, individual sizes, file count and expanded size. Closing it has no effect on the selection or write eligibility. It stays available after successful verification. Deselecting the item removes the inventory.

### Writing and verification

The dashboard displays the card, total size, available space when known, and any file conflicts. Write & Verify applies to the entire eligible selection, including filtered-out items. It never runs automatically. The dashboard shows the current operation, file and progress, then either an actionable error or verified completion. Back and selection controls are unavailable during writing. Cancel stops work at a safe boundary.

Completion stays on Choose Homebrew. Start Over clears session state and returns to SD Card Selection. The user can eject a physical SD card in Finder.

## Session State

Workflow execution state is session-scoped.

Changing the selected item list during the active session invalidates preparation state for removed items. Removed items must not remain in the file inventory, write plan, diagnostics or results.

The app must not persist across launches:

- Selected SD card identity
- Granted mounted volume paths or active scoped-access state
- Downloaded payloads
- Extracted archives
- Wilbrand imports
- Prepared SD layouts
- Write manifests
- Write session state

On launch, the app starts fresh at SD Card Selection. Each window owns its selections and preparation attempts. Returning to the dashboard preserves the current session without scanning Application Support. Deselecting an item cancels its work and drops its temporary files. Closing the window ends the session. Older Application Support files are left untouched.

## Failure and Retry Behavior

Failure states should be actionable.

Each error should answer these questions.

- What failed?
- Why did work stop?
- What can the user do next?
- Is it safe to retry?

Examples:

- Invalid selected volume: choose a different SD card or open Disk Utility.
- Public recipe catalog unavailable: retry catalog loading or continue with internal workflows only.
- Download failure: retry download when safe.
- Checksum mismatch: reject the payload and require a fresh trusted download.
- Unsafe archive entry: reject extraction and avoid staging unsafe content.
- Write failure: stop safely, report the affected file, and avoid pretending the workflow succeeded.
- Verification failure: report the mismatch and show troubleshooting guidance.
- Eject failure: allow retry and suggest manual Finder eject.

The app must never silently continue after a trust, validation, extraction, write, or verification failure.

### Current implementation

Write & Verify is an explicit, non-default action for the built-in checksum-pinned download. Imports and mixed selections are review-only. Before writing, the app checks scoped access, the original mount and volume identity, removable Secure Digital media, writable external storage, confirmed FAT32, paths, staged hashes, existing files and capacity. It keeps identical files and refuses replacements. Size estimates exclude filesystem overhead. A full card or an I/O error can still interrupt a copy.

The app publishes each new file separately and reopens all final files to verify length and SHA-256. Cancellation or failure can leave completed files and directories on the card. A retry verifies those files again. The dashboard marks the item saved only after verification.

Debug builds offer Use Simulated SD Card on the first screen. Each window owns an isolated temporary folder. Changing the card, starting over or closing the window removes that folder. Simulation exercises copying and verification without testing physical media, FAT32 behavior or sandbox access to a removable volume.

## Safety Principles

The workflow should follow these principles:

- No Full Disk Access gate.
- No hidden permission maze.
- User selection grants scoped filesystem access; Disk Arbitration validation determines SD card eligibility.
- Internal workflows and public recipes are selected up front in Choose Homebrew.
- Unselected optional items do not appear as skipped workflow steps.
- Preparation steps never write directly to the SD card.
- Downloads, imports, extraction, and validation happen in staging.
- Archive extraction must enforce destination containment before writing extracted files.
- The final write requires an explicit action and targets only the approved, validated SD card volume.
- Risky actions require clear user intent and are never default buttons.
- Destructive disk operations are out of scope.
- Ambiguous disk, scoped-access, recipe, source, archive, signature, or verification state fails safe.
