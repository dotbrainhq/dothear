#!/bin/zsh
# Builds dotHear for release: a signed DMG, notarized and stapled when a Developer ID is set up.
#
#   scripts/release.sh 1.0.0          Developer ID, notarized: what people download
#   scripts/release.sh 1.0.0 --dev    Apple Development, not notarized: runs on this Mac only
#
# The full release needs, once, on this Mac (nothing secret is in this file):
#   - a "Developer ID Application" certificate in the login Keychain
#   - DOTHEAR_TEAM set to that certificate's team
#   - xcrun notarytool store-credentials $DOTHEAR_NOTARY_PROFILE --apple-id <email> --team-id <team>
set -euo pipefail

version=${1:-}
mode=${2:-}
if [[ -z $version || ! $version =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    print -u2 "usage: scripts/release.sh <version, like 1.0.0> [--dev]"
    exit 2
fi

root=${0:A:h:h}
cd $root
profile=${DOTHEAR_NOTARY_PROFILE:-dothear-notary}
# The build number only goes up: one more for every commit.
build=$(git rev-list --count HEAD)
derived=$root/build/release
out=$derived/out/$version
app=$derived/Build/Products/Release/dotHear.app
dmg=$out/dotHear-$version.dmg

if [[ $mode == --dev ]]; then
    identity="Apple Development"
    notarize=false
    # The team the Debug build already signs with.
    team=${DOTHEAR_TEAM:-$(sed -n 's/.*DEVELOPMENT_TEAM: *//p' project.yml | head -1)}
else
    identity="Developer ID Application"
    notarize=true
    team=${DOTHEAR_TEAM:-}
    [[ -n $team ]] || { print -u2 "Set DOTHEAR_TEAM to the team of the Developer ID certificate."; exit 1 }
    [[ $(security find-identity -v -p codesigning) == *"Developer ID Application"*"($team)"* ]] \
        || { print -u2 "No Developer ID Application certificate for team $team in the Keychain yet."; exit 1 }
    xcrun notarytool history --keychain-profile $profile >/dev/null 2>&1 \
        || { print -u2 "No notary profile yet: xcrun notarytool store-credentials $profile --apple-id <email> --team-id $team"; exit 1 }
    if [[ -n $(git status --porcelain -- App CLI Packages project.yml) ]]; then
        print -u2 "There are uncommitted changes in the app's sources. Commit them first, so the build matches a commit."
        exit 1
    fi
fi

step() { print "\n== $1" }

step "Build $version ($build) with $identity"
mkdir -p $out
xcodegen generate >/dev/null
# A release never carries get-task-allow: Apple's notary refuses it.
xcodebuild -project dotHear.xcodeproj -scheme dotHear -configuration Release -derivedDataPath $derived \
    MARKETING_VERSION=$version CURRENT_PROJECT_VERSION=$build \
    CODE_SIGN_IDENTITY=$identity DEVELOPMENT_TEAM=$team CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    OTHER_CODE_SIGN_FLAGS=--timestamp \
    clean build 2>&1 | grep -E "error:|warning: .*sign|BUILD (SUCCEEDED|FAILED)" || true
[[ -d $app ]] || { print -u2 "The build did not produce dotHear.app."; exit 1 }

step "Check the signature"
codesign --verify --deep --strict --verbose=2 $app 2>&1 | tail -2
for part in $app/Contents/MacOS/*; do
    details=$(codesign -dv $part 2>&1)
    [[ $details == *"TeamIdentifier=$team"* ]] || { print -u2 "Not signed by team $team: $part"; exit 1 }
    entitlements=$(codesign -d --entitlements - $part 2>/dev/null) || { print -u2 "Can't read the signature: $part"; exit 1 }
    if [[ $entitlements == *get-task-allow* ]]; then print -u2 "Still has get-task-allow: $part"; exit 1; fi
done

notarize_file() {
    xcrun notarytool submit $1 --keychain-profile $profile --wait --timeout 30m | tee $out/notary-${1:t}.log | tail -3
    grep -q "status: Accepted" $out/notary-${1:t}.log || { print -u2 "Notarization didn't pass; see the log: xcrun notarytool log <id> --keychain-profile $profile"; exit 1 }
}

if $notarize; then
    step "Notarize the app"
    ditto -c -k --keepParent $app $out/dotHear.zip
    notarize_file $out/dotHear.zip
    xcrun stapler staple $app
    spctl --assess --type execute --verbose=2 $app
fi

step "Pack the DMG"
# A new folder in the system's temporary space each run, so nothing is ever deleted here.
stage=$(mktemp -d -t dothear-dmg)
ditto $app $stage/dotHear.app
ln -s /Applications $stage/Applications
hdiutil create -volname dotHear -srcfolder $stage -format UDZO -fs HFS+ -ov $dmg >/dev/null
codesign --force --sign $identity --timestamp $dmg

if $notarize; then
    step "Notarize the DMG"
    notarize_file $dmg
    xcrun stapler staple $dmg
    spctl --assess --type open --context context:primary-signature --verbose=2 $dmg
fi

# Updates, not set up yet. Once the feed is hosted and the update key exists, this is the
# place to sign the DMG for the feed and write its appcast entry. Until then SUFeedURL and
# SUPublicEDKey in project.yml stay empty and the app makes no update check.

step "Done"
print "DMG: $dmg ($(du -h $dmg | cut -f1))"
$notarize || print "Not notarized (--dev): it opens on this Mac only."
