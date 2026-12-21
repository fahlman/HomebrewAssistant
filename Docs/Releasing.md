# Releasing Homebrew Assistant

**Status, December 21, 2026:** nothing has been released, and the app isn't ready to
be. These steps are written but have never been run. Merging this document
approves no release. The plan and its open work are in
[#88](https://github.com/fahlman/HomebrewAssistant/issues/88).

`REPO_AGENTS.md` owns the checks, the Mac time rule, the tools, and the
[release paths and hold switch](../REPO_AGENTS.md#releases). The shared
[release rules](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/dependencies-and-releases.md)
apply too.

## What only Ryan does

- Approve each release, naming its version and commit. Approving a merge doesn't
  approve a release.
- Create or approve the Developer ID certificate and the notarization sign-in, and
  answer every password and Keychain prompt. Agents never see, type, or copy a
  password, private key, or token, and none goes in a command, a log, this
  repository, or GitHub.
- Decide where the update page and update feed live, and who can download the app.
  This repository is public, so its GitHub releases would be too.
- Try the finished app with a real SD card.

## What has to exist first

| Needed | Now |
|---|---|
| Writing to the SD card, verifying it, and ejecting it | Not on `main`: [#80](https://github.com/fahlman/HomebrewAssistant/issues/80), [#9](https://github.com/fahlman/HomebrewAssistant/issues/9) |
| Every unit test can run | One suite must be skipped until [#96](https://github.com/fahlman/HomebrewAssistant/issues/96) is fixed |
| A decision on App Sandbox for 1.0 | `ROADMAP.md` leaves it out of 1.0, but the project has it on, with read-only access to chosen files |
| Updates through Sparkle | The package is linked, but no code uses it |
| Developer ID signing | The project signs for development only. There is no export options file |
| Notarization | No saved sign-in is recorded |
| A publishing script that reads the hold switch | None |

Each of these is its own reviewed change or decision.

### Settings Sparkle needs

From Sparkle's [setup](https://sparkle-project.org/documentation/) and
[sandboxing](https://sparkle-project.org/documentation/sandboxing/) guides. Read them
again when doing the work.

- `SUFeedURL` (the feed's address) and `SUPublicEDKey` (this app's public key) in the
  built app's `Info.plist`. The project generates that file, so check that both keys
  reach the built app. Installed copies find and trust updates only through them, so
  neither changes after the first release.
- If the sandbox stays on: `SUEnableInstallerLauncherService` set to `YES`, and the
  entitlement `com.apple.security.temporary-exception.mach-lookup.global-name` with
  `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` and `$(PRODUCT_BUNDLE_IDENTIFIER)-spki`. Adding
  that sandbox exception needs Ryan's OK.
- Outgoing network access (`com.apple.security.network.client`), which the app already
  has. Ryan approved it for updates in every app that uses Sparkle on December 21,
  2026. With it, leave Sparkle's downloader service off.
- A higher build number (`CURRENT_PROJECT_VERSION`) for every published build. Sparkle
  uses it to find the newest one.

### The update signing key

This app gets its own Sparkle key. Ryan approved making it without asking him again,
on December 21, 2026, but **only once the update feature is ready**. It isn't yet, so
don't make one now. That approval doesn't cover Developer ID, notarization, or
publishing.

1. Always name this app's account. Without `--account`, Sparkle's tools use a shared
   default account, which may hold another app's key.
2. Check that the account is empty. This prints only a public key. If it finds one,
   stop and find out where it came from:

   ```sh
   generate_keys --account fahlsing.com.Homebrew-Assistant -p
   ```

3. Make the key. It stays in Ryan's login Keychain, and the tool prints the public key
   for `SUPublicEDKey`:

   ```sh
   generate_keys --account fahlsing.com.Homebrew-Assistant
   ```

4. Tell the project coordinator, so Ryan can back it up. Never export, import, print, log,
   or commit the private key, so never use the `-x` or `-f` options. Never replace a key
   or use one app's key for another.

## Release steps

Do each step deliberately. If one fails, stop, keep its output, and fix the cause.
Never reuse a build number, move a tag, or replace a published file.

### 1. Choose the version

1. Set `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in a reviewed pull request.
   They are 1.0 and 1 today. The tag is the marketing version, such as `1.0`.
2. After it merges, use a clean worktree at that exact commit on `main`.
3. Open a release issue. Record the full commit, version, build, `Package.resolved`,
   and the Xcode, Swift, SDK, and macOS versions there. Keep the files each step
   makes in `~/.claude-agent-work/evidence/HomebrewAssistant/<release issue>/`.

### 2. Run the checks

Run the unit tests and the UI tests as `REPO_AGENTS.md` says. Both start the app, so
they need a granted time.

### 3. Archive and export

This needs a Developer ID certificate and an export options file with the method
`developer-id`. Neither command
starts the app, but signing can bring up a Keychain prompt that only Ryan may answer.
Until that's settled, ask for a time with Ryan present.

```sh
xcodebuild archive -project "Homebrew Assistant.xcodeproj" \
  -scheme "Homebrew Assistant" -destination 'generic/platform=macOS' \
  -derivedDataPath DerivedData -onlyUsePackageVersionsFromResolvedFile \
  -archivePath "$release_dir/Homebrew Assistant.xcarchive"
xcodebuild -exportArchive \
  -archivePath "$release_dir/Homebrew Assistant.xcarchive" \
  -exportOptionsPlist "$export_options" -exportPath "$release_dir/export"
```

Xcode's archive and export sign Sparkle's helper tools correctly. Don't re-sign the
app by hand, and never sign with `--deep`.

### 4. Check the signature

```sh
app="$release_dir/export/Homebrew Assistant.app"
codesign --verify --deep --strict --verbose=2 "$app"
codesign --display --verbose=4 "$app"
codesign --display --entitlements - --xml "$app"
```

Continue only if all of these hold:

- It is signed by a Developer ID Application certificate for this project's team, with
  the hardened runtime and a secure timestamp.
- The version, build, and minimum macOS are the ones recorded in step 1.
- The entitlements match the project's file. Xcode may add signing identifiers, but
  `com.apple.security.get-task-allow`, which is for debugging, must be absent.

### 5. Notarize and package

This sends the app to Apple. `$notary_profile` is the name of a sign-in Ryan saved in
his Keychain.

```sh
ditto -c -k --keepParent "$app" "$release_dir/for-apple.zip"
xcrun notarytool submit "$release_dir/for-apple.zip" \
  --keychain-profile "$notary_profile" --wait
xcrun notarytool log "$submission_id" --keychain-profile "$notary_profile" \
  "$release_dir/notary-log.json"
```

Submit once. If the wait is interrupted, look up the same submission with
`xcrun notarytool info` instead of sending it again. Continue only if the status is
Accepted, and read the log even then.

```sh
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=4 "$app"
ditto -c -k --keepParent "$app" "$release_dir/Homebrew-Assistant-$version.zip"
cd "$release_dir" && shasum -a 256 "Homebrew-Assistant-$version.zip" \
  > "Homebrew-Assistant-$version.zip.sha256"
```

Make the download after stapling, and never publish `for-apple.zip`.

### 6. Try it

Ryan opens the exported app and prepares, writes, verifies, and ejects a real SD card.
Agents don't do this step, and no automated test writes to a real card. Record what he
tried and any limits.

### 7. Ask Ryan to approve

Give him the version, the commit, the checks, what he tried, the known limits, and who
will be able to download it. Record his answer in the release issue. Without a yes to
that version and commit, stop here.

### 8. Publish

Read the hold switch before each part, and stop if a hold is open or can't be ruled out.

1. Create a **draft** GitHub release for the exact commit, with the ZIP, its checksum
   file, and the notes. Download the draft's ZIP and compare its checksum.
2. Publish the draft, which creates the tag.
3. Update the feed with Sparkle's
   `generate_appcast --account fahlsing.com.Homebrew-Assistant`. If Keychain asks for
   access to the key, only Ryan answers. Check the new entry's version,
   build, minimum macOS, address, length, and signature, then publish the feed.

### 9. Check what people get

- Download the ZIP and the feed the way a stranger would, without a GitHub sign-in, and
  compare the checksum.
- Update an older installed copy through Sparkle, with Ryan present. The first release
  has no older copy, so say that this couldn't be checked yet.
- Record the tag, commit, file checksums, notarization ID, and links in the release
  issue. Call the app signed, notarized, or available only with that proof.
