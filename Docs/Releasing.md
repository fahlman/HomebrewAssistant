# Releasing Homebrew Assistant

**Status, December 21, 2026:** nothing has been released, and the app isn't ready to
be. These steps have never been run, and one part they need, the publishing script,
doesn't exist yet. Merging this document approves no release. The plan and its open
work are in [#88](https://github.com/fahlman/HomebrewAssistant/issues/88).

`REPO_AGENTS.md` owns the checks, the Mac time rule, the tools, and the
[release paths and hold](../REPO_AGENTS.md#releases). The shared
[release rules](https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/dependencies-and-releases.md)
apply too.

## Who decides what

**Only Ryan:**

- Asks for a release to be prepared, and later approves publishing that exact version
  and commit. Approving a merge does neither.
- Creates the Developer ID certificate and saves the notarization sign-in, types every
  password, and answers every Keychain prompt. Agents never see, type, or copy a
  password, private key, or token, and none goes in a command, a log, this repository,
  or GitHub.
- Decides where the update page and feed live, and who can download the app. This
  repository is public, so its GitHub releases would be too.
- Tries the finished app with a real SD card.

**Already approved by Ryan, on December 21, 2026,** for his apps:

| Approved | Not covered |
|---|---|
| Developer ID signing and notarizing, without asking each time | Publishing, or creating a certificate or a sign-in |
| Outgoing network access for updates in apps that use Sparkle | Any other access |
| Sparkle's update helper in sandboxed apps, with the exception it needs to work | Any other sandbox exception |
| One Sparkle signing key per app, made once that app's update feature is ready | Making it earlier, or sharing or replacing a key |

Having a certificate, a key, or a saved sign-in on a Mac is not permission to use it.
Steps 3 and 5 say what to confirm first.

## What has to exist first

| Needed | Now |
|---|---|
| Writing to the SD card, verifying it, and ejecting it | Not on `main`: [#80](https://github.com/fahlman/HomebrewAssistant/issues/80), [#9](https://github.com/fahlman/HomebrewAssistant/issues/9) |
| Every unit test can run | One suite must be skipped until [#96](https://github.com/fahlman/HomebrewAssistant/issues/96) is fixed |
| A decision on App Sandbox for 1.0 | `ROADMAP.md` leaves it out of 1.0, but the project has it on, with read-only access to chosen files |
| Updates through Sparkle | The package is linked, but no code uses it |
| Developer ID signing | The project signs for development only, and has no export options file |
| Notarization | No saved sign-in is recorded |
| A publishing script that reads the hold switch | None, so nothing can be published by these steps |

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
  `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` and `$(PRODUCT_BUNDLE_IDENTIFIER)-spki`.
- Outgoing network access (`com.apple.security.network.client`), which the app already
  has. With it, leave Sparkle's downloader service off.

### The update signing key

**Don't make a key now:** the update feature isn't ready.

1. Always name this app's account. Without `--account`, Sparkle's tools use a shared
   default account, which may hold another app's key.
2. Look for an existing key. This prints only a public key:

   ```sh
   generate_keys --account fahlsing.com.Homebrew-Assistant -p
   ```

   Go on **only** if it says exactly `No existing signing key found!`. Every failure
   exits with an error, so the exit status alone doesn't show that there is no key. If
   it prints a key, or reports denied or canceled access, a damaged item, or anything
   else, stop and tell the project coordinator.
3. Make the key. It stays in Ryan's login Keychain, and the tool prints the public key
   for `SUPublicEDKey`:

   ```sh
   generate_keys --account fahlsing.com.Homebrew-Assistant
   ```

4. Tell the project coordinator, so Ryan can back it up. Never export, import, print,
   log, or commit the private key, so never use the `-x` or `-f` options. Never replace
   a key, or use one app's key for another.

## Release steps

Do each step deliberately. If one fails, stop, keep its output, and fix the cause.
Never reuse a build number, move a tag, or replace a published file.

### 1. Choose the version

1. Start only when Ryan has asked for a release. Open a release issue, and link his
   request there.
2. Set `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in a reviewed pull request.
   They are 1.0 and 1 today. Use a three-part version, such as `1.0.0`, so the tag is
   `v` and the version: `v1.0.0`. Every published build needs a higher build number than
   all earlier ones, because Sparkle uses it to find the newest.
3. After it merges, use a clean worktree at that exact commit on `main`.
4. Record these in the release issue: the full commit, tag, version, build, minimum
   macOS, `Package.resolved`, and the Xcode, Swift, SDK, and macOS versions used.

Run the later steps in one Bash session, from the worktree's top folder. Start it with
this block, with the real values filled in, and run it again in any new session. It
stops on a missing or wrong value:

```sh
set -euo pipefail
release_commit=FULL_COMMIT
version=1.0.0
build=1
minimum_macos=27.3
issue=RELEASE_ISSUE_NUMBER
export_options=/ABSOLUTE/PATH/ExportOptions.plist
notary_profile=PROFILE_NAME

tag="v$version"
zip="Homebrew-Assistant-$version.zip"
release_dir="$HOME/.claude-agent-work/evidence/HomebrewAssistant/release-$issue"
app="$release_dir/export/Homebrew Assistant.app"
echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+'
echo "$build" | grep -Eqx '[0-9]+'
echo "$issue" | grep -Eqx '[0-9]+'
test "$(git rev-parse HEAD)" = "$release_commit"
test -z "$(git status --porcelain)"
plutil -lint "$export_options"
test "$(plutil -extract method raw -o - "$export_options")" = developer-id
mkdir -p "$release_dir/feed"

check_app() {
  local plist="$1/Contents/Info.plist"
  test "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" = fahlsing.com.Homebrew-Assistant
  test "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" = "$version"
  test "$(plutil -extract CFBundleVersion raw -o - "$plist")" = "$build"
  test "$(plutil -extract LSMinimumSystemVersion raw -o - "$plist")" = "$minimum_macos"
  codesign --verify --deep --strict --verbose=2 "$1"
}
```

### 2. Run the checks

Run the unit tests and the UI tests as `REPO_AGENTS.md` says. Both start the app, so
they need a granted time.

### 3. Archive and export

**Confirm first:** the release issue links Ryan's request for this release and his
approval to sign, he hasn't withdrawn either, and no hold or stop covers this work.
Otherwise stop, even if the certificate is on this Mac.

Neither command starts the app, but signing can bring up a Keychain prompt that only
Ryan may answer. If one appears, stop and tell him.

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

### 4. Check the built app

```sh
check_app "$app"
codesign --display --verbose=4 "$app"
codesign --display --entitlements - --xml "$app"
```

`check_app` compares the app's identifier, version, build, and minimum macOS with step
1, and checks its signature. Continue only if these hold too:

- It is signed by a Developer ID Application certificate for this project's team, with
  the hardened runtime and a secure timestamp.
- The entitlements match the project's file. Xcode may add signing identifiers, but
  `com.apple.security.get-task-allow`, which is for debugging, must be absent.

### 5. Notarize and package

**Confirm first:** this uploads the app to Apple. Check the release issue again for
Ryan's request and his approval to notarize, and for any hold or stop since step 3.
Otherwise stop, even if the sign-in is saved on this Mac.

Submit once, and save the submission's ID before waiting:

```sh
ditto -c -k --keepParent "$app" "$release_dir/for-apple.zip"
xcrun notarytool submit "$release_dir/for-apple.zip" \
  --keychain-profile "$notary_profile" --output-format plist \
  > "$release_dir/notary-submit.plist"
submission_id=$(plutil -extract id raw -o - "$release_dir/notary-submit.plist")
printf '%s\n' "$submission_id" | tee "$release_dir/notary-id.txt"
```

If that output is lost, find the ID with `xcrun notarytool history` before deciding
whether to send anything again. In a new session, read it back from `notary-id.txt`.

```sh
xcrun notarytool wait "$submission_id" --keychain-profile "$notary_profile"
xcrun notarytool info "$submission_id" --keychain-profile "$notary_profile" \
  --output-format plist > "$release_dir/notary-result.plist"
xcrun notarytool log "$submission_id" --keychain-profile "$notary_profile" \
  "$release_dir/notary-log.json"
test "$(plutil -extract status raw -o - "$release_dir/notary-result.plist")" = Accepted
```

Read the log even when the status is Accepted. Then attach Apple's ticket, make the
download, and check the app inside it:

```sh
xcrun stapler staple "$app"
xcrun stapler validate "$app"
ditto -c -k --keepParent "$app" "$release_dir/feed/$zip"
(cd "$release_dir/feed" && shasum -a 256 "$zip") > "$release_dir/$zip.sha256"
mkdir "$release_dir/unpacked"
ditto -x -k "$release_dir/feed/$zip" "$release_dir/unpacked"
check_app "$release_dir/unpacked/Homebrew Assistant.app"
spctl --assess --type execute --verbose=4 "$release_dir/unpacked/Homebrew Assistant.app"
```

The final ZIP goes in `feed/`, apart from `for-apple.zip`, which is never published.

### 6. Try it

Ryan opens the app from the final ZIP and prepares, writes, verifies, and ejects a real
SD card. Agents don't do this step, and no automated test writes to a real card. Record
what he tried and any limits.

### 7. Prepare the update feed

Do this **before** anything is published, so a broken feed is found first. It uses this
app's Sparkle key, so Keychain may ask Ryan.

`feed/` holds only the new ZIP, its notes as a `.md` file with the same name, and, after
the first release, a copy of the live feed. Keep earlier ZIPs out: the tool gives every
ZIP in the folder the same download address, which would break their links.

```sh
feed_url=ADDRESS_IN_SUFeedURL
download_prefix="https://github.com/fahlman/HomebrewAssistant/releases/download/$tag/"
feed="$release_dir/feed/$(basename "$feed_url")"
sparkle_bin="$PWD/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
account=fahlsing.com.Homebrew-Assistant

# Skip these two lines for the first release only.
curl --disable --fail --silent --show-error --location --output "$feed" "$feed_url"
cp "$feed" "$release_dir/feed-before.xml"

"$sparkle_bin/generate_appcast" --account "$account" \
  --download-url-prefix "$download_prefix" --embed-release-notes \
  --maximum-versions 0 --maximum-deltas 0 "$release_dir/feed"
```

- `download_prefix` is where this version's ZIP will be, and must end in `/`. The value
  above fits a GitHub release. Change it if Ryan chooses another place.
- `--maximum-versions 0` keeps every earlier entry. Without it, the tool drops all but
  the newest few.
- `--maximum-deltas 0` makes no partial updates, so each entry has one file to check.

The tool only warns when the key doesn't match the app, so check the entry itself:

```sh
item="//item[*[local-name()='version']='$build']"
value() { xmllint --xpath "string($item/$1)" "$feed"; }
test "$(value "*[local-name()='shortVersionString']")" = "$version"
test "$(value "*[local-name()='minimumSystemVersion']")" = "$minimum_macos"
test "$(value 'enclosure/@url')" = "$download_prefix$zip"
test "$(value 'enclosure/@length')" = "$(stat -f %z "$release_dir/feed/$zip")"
signature=$(value "enclosure/@*[local-name()='edSignature']")
test -n "$signature"
"$sparkle_bin/sign_update" --account "$account" --verify "$release_dir/feed/$zip" "$signature"
test "$(xmllint --xpath "count($item/*[local-name()='deltas'])" "$feed")" = 0
```

Compare the feed with `feed-before.xml` too: every earlier entry must be there, unchanged.

### 8. Ask Ryan to approve publishing

Give him the version, the commit, the checks, what he tried, the known limits, and who
will be able to download it. Record his answer in the release issue. Signing and
notarizing were approved separately, and neither approves this.

Without a yes to that version and commit, stop. If he doesn't want public downloads,
stop before uploading anything to GitHub, because this repository is public.

### 9. Publish

Only the publishing script does this step. **It doesn't exist yet, so stop here until it
does.** Checking a hold by hand never replaces it. The script reads the hold switch
before each write, stops if a hold is open or can't be ruled out, and works in this
order:

1. Check that the tag and a release for this version don't exist yet, on GitHub as well
   as locally. If either does, stop.
2. Create a **draft** GitHub release for the exact commit, with the ZIP, its checksum
   file, and the notes. Download the draft's ZIP and compare its checksum.
3. Publish the draft, which creates the tag. Check that the tag points to the approved
   commit. If it doesn't, stop: tags here can't be moved or deleted.
4. Download the ZIP from the exact address in the prepared feed, without a GitHub
   sign-in, and compare its checksum.
5. Only then publish the feed from step 7, unchanged.

If a run stops partway, keep what it did and ask Ryan how to finish.

### 10. Check what people get

- Fetch the feed from the app's own `SUFeedURL`, without any sign-in. Take the new
  entry's address from **that** feed, download exactly that file, and check its length,
  checksum, and signature. Do the same for any partial update the feed lists.
- Update an older installed copy through Sparkle, with Ryan present. The first release
  has no older copy, so say that this couldn't be checked yet.
- Record the tag, commit, file checksums, notarization ID, and links in the release
  issue. Call the app signed, notarized, or available only with that proof.
