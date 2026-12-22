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
- Tries the finished app with a real SD card.

**Already approved by Ryan, on December 21, 2026,** for his apps:

| Approved | Not covered |
|---|---|
| Developer ID signing and notarizing, without asking each time | Publishing, or creating a certificate or a sign-in |
| Outgoing network access for updates in apps that use Sparkle | Any other access |
| Sparkle's update helper in sandboxed apps, with the exception it needs to work | Any other sandbox exception |
| One Sparkle signing key per app, made once that app's update feature is ready | Making it earlier, or sharing or replacing a key |

He also decided that day that this app's downloads and updates will be **public, on
GitHub**. That settles where they go and who can get them. It approves no release, tag,
or upload, and no change to a repository setting.

Having a certificate, a key, or a saved sign-in on a Mac is not permission to use it.
Steps 3 and 5 say what to confirm first.

## What has to exist first

| Needed | Now |
|---|---|
| Writing to the SD card, verifying it, and ejecting it | Not on `main`: [#80](https://github.com/fahlman/HomebrewAssistant/issues/80), [#9](https://github.com/fahlman/HomebrewAssistant/issues/9) |
| Every unit test can run | One suite must be skipped until [#96](https://github.com/fahlman/HomebrewAssistant/issues/96) is fixed |
| Read and write access to the chosen SD card, inside App Sandbox | The sandbox is on and stays on for 1.0. `main` can only read chosen files, and [#80](https://github.com/fahlman/HomebrewAssistant/issues/80) needs it to write |
| Updates through Sparkle | The package is linked, but no code uses it |
| The update feed's exact address | Not chosen. It will be on GitHub, and can't change after the first release |
| Developer ID signing | `ExportOptions.plist` says how to export the app. No export has been tried. On December 21, 2026, this Mac's keychain had a Developer ID Application certificate for the project's team |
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
- Because App Sandbox stays on: `SUEnableInstallerLauncherService` set to `YES`, and the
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
   If a package's pinned version changed since the last release, also check here that
   `Homebrew Assistant/Resources/Credits.rtf` holds the license from the new version.
3. After it merges, use a clean worktree at that exact commit on `main`.
4. Record these in the release issue: the full commit, tag, version, build, minimum
   macOS, `Package.resolved`, and the Xcode, Swift, SDK, and macOS versions used.

#### Candidates

Each try at building a release is a **candidate**, named by its version, build, commit,
and attempt, such as `1.0.0-1-0123456789ab-1`. It has two folders of its own:

- **`stage`**, in the worktree's ignored `build/` folder, holds the archive, the app, and
  the ZIPs. Keep the worktree until the release is published or dropped.
- **`evidence`**, in the release issue's evidence folder, holds only records: what was
  built, Apple's answers, checksums, and copies of the feed. Builds don't go there.

A session is either `new` or `resume`:

- **`new`** starts a candidate. It stops if that candidate already exists, or if any
  issue's records on this Mac show that this version and build number may have gone to
  Apple.
- **`resume`** goes on with one. It stops unless the commit, version, build, minimum
  macOS, export options, and packages match the record, and the app is the same one that
  passed step 4.

| What happened | What to do |
|---|---|
| Step 3 or 4 failed or was interrupted | Start `new` with the next `attempt`. Never continue a partial archive |
| Interrupted during or after the upload to Apple | `resume`, then follow step 5. Never send it again just because the answer is missing |
| Apple rejected it, or it changed after the upload | Fix the cause, and raise the build number in a reviewed pull request |
| Interrupted after Apple accepted it | `resume`, and run the unfinished step again |
| Interrupted while publishing | Stop, and ask Ryan how to finish |

#### Start or resume a session

Run the later steps in one Bash session, from the worktree's top folder. Start every
session with this block, with the real values filled in. A missing or wrong value ends the
session, sometimes without a message, and nothing in it replaces an existing record:

```sh
set -euo pipefail
set -o noclobber
mode=new
release_commit=FULL_COMMIT
version=1.0.0
build=1
attempt=1
minimum_macos=27.3
issue=RELEASE_ISSUE_NUMBER
export_options="$PWD/ExportOptions.plist"
notary_profile=PROFILE_NAME

tag="v$version"
zip="Homebrew-Assistant-$version.zip"
candidate="$version-$build-${release_commit:0:12}-$attempt"
records="$HOME/.claude-agent-work/evidence/HomebrewAssistant/issue-$issue"
evidence="$records/$candidate"
stage="$PWD/build/release/$candidate"
app="$stage/export/Homebrew Assistant.app"
upload="$stage/for-apple-$candidate.zip"
run=$(date +%Y%m%d-%H%M%S)

fail() { echo "STOP: $1" >&2; exit 1; }
check_source() {
  local head changes
  head=$(git rev-parse HEAD) || fail "Git can't read the commit"
  changes=$(git status --porcelain) || fail "Git can't read the worktree's status"
  [ "$head" = "$release_commit" ] || fail "this isn't the release commit"
  [ -z "$changes" ] || fail "the worktree has changes"
}
check_app() {
  local plist="$1/Contents/Info.plist"
  test "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" = fahlsing.com.Homebrew-Assistant
  test "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" = "$version"
  test "$(plutil -extract CFBundleVersion raw -o - "$plist")" = "$build"
  test "$(plutil -extract LSMinimumSystemVersion raw -o - "$plist")" = "$minimum_macos"
  codesign --verify --deep --strict --verbose=2 "$1"
}
app_hash() { codesign --display --verbose=4 "$1" 2>&1 | grep '^CDHash='; }
facts() {
  printf '%s\n' "commit $release_commit" "version $version" "build $build" \
    "attempt $attempt" "minimum macOS $minimum_macos"
  shasum -a 256 < "$export_options"
  shasum -a 256 < "Homebrew Assistant.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
}

echo "$release_commit" | grep -Eqx '[0-9a-f]{40}'
echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+'
echo "$build" | grep -Eqx '[0-9]+'
echo "$attempt" | grep -Eqx '[0-9]+'
echo "$issue" | grep -Eqx '[0-9]+'
check_source
git fetch origin main
git merge-base --is-ancestor "$release_commit" origin/main
git check-ignore -q "$stage/file"
plutil -lint "$export_options"
test "$(plutil -extract method raw -o - "$export_options")" = developer-id

case "$mode" in
  new)
    if compgen -G "${records%/*}/issue-*/$version-$build-*/notary-submit*.plist" > /dev/null; then
      fail "this version and build number may already have gone to Apple"
    fi
    mkdir -p "$records" "$PWD/build/release"
    mkdir "$evidence" "$stage"
    facts > "$evidence/candidate.txt"
    ;;
  resume)
    facts | diff "$evidence/candidate.txt" -
    recorded=$(cat "$evidence/app-hash.txt")
    current=$(app_hash "$app")
    test "$current" = "$recorded"
    check_app "$app"
    ;;
  *) fail "mode must be new or resume" ;;
esac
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

The source is checked again right before the archive, and once more after it:

```sh
test "$mode" = new
check_source
xcodebuild archive -project "Homebrew Assistant.xcodeproj" \
  -scheme "Homebrew Assistant" -destination 'generic/platform=macOS' \
  -derivedDataPath "$stage/DerivedData" -onlyUsePackageVersionsFromResolvedFile \
  -archivePath "$stage/Homebrew Assistant.xcarchive"
check_source
xcodebuild -exportArchive \
  -archivePath "$stage/Homebrew Assistant.xcarchive" \
  -exportOptionsPlist "$export_options" -exportPath "$stage/export"
```

Xcode's archive and export sign Sparkle's helper tools correctly. Don't re-sign the
app by hand, and never sign with `--deep`.

`ExportOptions.plist` signs with a Developer ID Application certificate that is already in
the keychain. If there is none, the export fails. Don't switch it to automatic signing to
get past that, because Xcode could then create a certificate, and only Ryan does that.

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

Then record which app passed. A session can resume only with this exact app:

```sh
app_hash "$app" > "$evidence/app-hash.txt"
```

### 5. Notarize and package

**Confirm first:** this uploads the app to Apple. Check the release issue again for
Ryan's request and his approval to notarize, and for any hold or stop since step 3.
Otherwise stop, even if the sign-in is saved on this Mac.

**Make the upload.** Its name includes the candidate, so Apple's list shows which one it
was:

```sh
test ! -e "$evidence/for-apple.sha256"
ditto -c -k --keepParent "$app" "$upload"
shasum -a 256 < "$upload" > "$evidence/for-apple.sha256"
```

**Send it once.** This stops before sending anything if a record of an earlier try
exists:

```sh
recorded=$(cat "$evidence/for-apple.sha256")
current=$(shasum -a 256 < "$upload")
test "$current" = "$recorded"
xcrun notarytool submit "$upload" --keychain-profile "$notary_profile" \
  --output-format plist > "$evidence/notary-submit.plist"
submission_id=$(plutil -extract id raw -o - "$evidence/notary-submit.plist")
printf '%s\n' "$submission_id" > "$evidence/notary-id.txt"
```

**If that was interrupted,** `notary-submit.plist` exists but `notary-id.txt` may not.
Don't send it again. Resume, and look for the upload's name in Apple's list:

```sh
xcrun notarytool history --keychain-profile "$notary_profile"
```

- If it's there, write its ID to `notary-id.txt` and go on.
- If it isn't, wait and look again, because it may still be arriving. Send again only
  once the project coordinator agrees that it never arrived. Then rename the old record
  to `notary-submit-failed-<time>.plist`, and write down why.

**Wait for Apple's answer.** This can be run again in a new session:

```sh
submission_id=$(cat "$evidence/notary-id.txt")
xcrun notarytool wait "$submission_id" --keychain-profile "$notary_profile"
xcrun notarytool info "$submission_id" --keychain-profile "$notary_profile" \
  --output-format plist > "$evidence/notary-result-$run.plist"
xcrun notarytool log "$submission_id" --keychain-profile "$notary_profile" \
  "$evidence/notary-log-$run.json"
test "$(plutil -extract name raw -o - "$evidence/notary-result-$run.plist")" = "$(basename "$upload")"
test "$(plutil -extract status raw -o - "$evidence/notary-result-$run.plist")" = Accepted
```

Read the log even when the status is Accepted.

**Make the download.** This attaches Apple's ticket, then checks the app inside the
finished ZIP. The ZIP and its checksum reach `final/` together, only after every check
passes:

```sh
test ! -e "$stage/final"
xcrun stapler staple "$app"
xcrun stapler validate "$app"
mkdir "$stage/packing-$run" "$stage/unpacked-$run"
ditto -c -k --keepParent "$app" "$stage/packing-$run/$zip"
(cd "$stage/packing-$run" && shasum -a 256 "$zip" > "$zip.sha256")
ditto -x -k "$stage/packing-$run/$zip" "$stage/unpacked-$run"
unpacked="$stage/unpacked-$run/Homebrew Assistant.app"
check_app "$unpacked"
recorded=$(cat "$evidence/app-hash.txt")
current=$(app_hash "$unpacked")
test "$current" = "$recorded"
xcrun stapler validate "$unpacked"
spctl --assess --type execute --verbose=4 "$unpacked"
cp "$stage/packing-$run/$zip.sha256" "$evidence/final-$run.sha256"
mv "$stage/packing-$run" "$stage/final"
```

Only the ZIP in `final/` is ever published, never the one made for Apple.

### 6. Try it

Ryan opens the app from the ZIP in `final/` and prepares, writes, verifies, and ejects a real
SD card. Agents don't do this step, and no automated test writes to a real card. Record
what he tried and any limits.

### 7. Prepare the update feed

Do this **before** anything is published, so a broken feed is found first. It uses this
app's Sparkle key, so Keychain may ask Ryan.

Each run makes a fresh `feed-<time>` folder. It holds only the new ZIP, its notes, and,
after the first release, a copy of the live feed. Keep earlier ZIPs out: the tool gives
every ZIP in the folder the same download address, which would break their links.

```sh
feed_url=ADDRESS_IN_SUFeedURL
notes=/ABSOLUTE/PATH/NOTES.md
first_release=no
download_prefix="https://github.com/fahlman/HomebrewAssistant/releases/download/$tag/"
feed_dir="$stage/feed-$run"
feed="$feed_dir/$(basename "$feed_url")"
sparkle_bin="$stage/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
account=fahlsing.com.Homebrew-Assistant

(cd "$stage/final" && shasum -a 256 -c "$zip.sha256")
mkdir "$feed_dir"
cp "$stage/final/$zip" "$feed_dir/$zip"
cp "$notes" "$feed_dir/${zip%.zip}.md"
if [ "$first_release" != yes ]; then
  curl --disable --fail --silent --show-error --location --output "$feed" "$feed_url"
  cp "$feed" "$evidence/feed-before-$run.xml"
fi

"$sparkle_bin/generate_appcast" --account "$account" \
  --download-url-prefix "$download_prefix" --embed-release-notes \
  --maximum-versions 0 --maximum-deltas 0 "$feed_dir"
```

- `download_prefix` is where this version's ZIP will be, and must end in `/`. The value
  above is this version's GitHub release.
- `--maximum-versions 0` keeps every earlier entry. Without it, the tool drops all but
  the newest few.
- `--maximum-deltas 0` makes no partial updates, so each entry has one file to check.

The tool only warns when the key doesn't match the app, so check the entry itself:

```sh
item="//item[*[local-name()='version']='$build']"
value() { xmllint --xpath "string($item/$1)" "$feed"; }
size=$(stat -f %z "$feed_dir/$zip")
test "$(value "*[local-name()='shortVersionString']")" = "$version"
test "$(value "*[local-name()='minimumSystemVersion']")" = "$minimum_macos"
test "$(value 'enclosure/@url')" = "$download_prefix$zip"
test "$(value 'enclosure/@length')" = "$size"
signature=$(value "enclosure/@*[local-name()='edSignature']")
test -n "$signature"
"$sparkle_bin/sign_update" --account "$account" --verify "$feed_dir/$zip" "$signature"
test "$(xmllint --xpath "count($item/*[local-name()='deltas'])" "$feed")" = 0
cp "$feed" "$evidence/feed-checked-$run.xml"
```

Compare `feed-checked-<time>.xml` with `feed-before-<time>.xml` too: every earlier entry
must be there, unchanged. Name the checked file in the release issue, because step 9
publishes exactly that one.

### 8. Ask Ryan to approve publishing

Give him the version, the commit, the checks, what he tried, and the known limits, and
remind him that anyone will be able to download it. Record his answer in the release
issue. Signing and notarizing were approved separately, and neither approves this.

Without a yes to that version and commit, stop, and upload nothing to GitHub.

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
5. Only then publish the checked feed from step 7, unchanged.

If a run stops partway, keep what it did and ask Ryan how to finish.

### 10. Check what people get

- Fetch the feed from the app's own `SUFeedURL`, without any sign-in. Take the new
  entry's address from **that** feed, download exactly that file, and check its length,
  checksum, and signature. Do the same for any partial update the feed lists.
- Update an older installed copy through Sparkle, with Ryan present. The first release
  has no older copy, so say that this couldn't be checked yet.
- Record the tag, commit, file checksums, notarization ID, and links in the release
  issue. Call the app signed, notarized, or available only with that proof.
