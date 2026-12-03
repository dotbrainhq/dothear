#!/bin/zsh
# Builds dotHear for release: a signed DMG, notarized and stapled when a Developer ID is set up.
#
#   scripts/release.sh 1.0.0          Developer ID, notarized: what people download
#   scripts/release.sh 1.0.0 --dev    Apple Development, not notarized: runs on this Mac only
#   scripts/release.sh 1.0.0 --resume  carry on after Apple's notary took longer than the wait:
#                                      the same build, the same submission, nothing sent twice
#
# The full release needs, once, on this Mac (nothing secret is in this file):
#   - Xcode signed in to the team, and its "Developer ID Application" certificate in the
#     login Keychain. Xcode does the signing itself (archive, then export), nothing by hand.
#   - xcrun notarytool store-credentials dotbrain-notary --apple-id <email> --team-id <team>
#     (DOTHEAR_NOTARY_PROFILE for another name; DOTHEAR_TEAM for a team other than project.yml's)
#   - Sparkle's update key: generate_keys --account dotbrain (DOTHEAR_UPDATE_KEY for another name)
set -euo pipefail

version=${1:-}
mode=${2:-}
if [[ -z $version || ! $version =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    print -u2 "usage: scripts/release.sh <version, like 1.0.0> [--dev | --resume]"
    exit 2
fi

root=${0:A:h:h}
cd $root
# The notary sign-in is saved once for all Dotbrain apps, under this name.
profile=${DOTHEAR_NOTARY_PROFILE:-dotbrain-notary}
# The build number only goes up: one more for every commit.
build=$(git rev-list --count HEAD)
# The update key's name in the Keychain, and the folder on the web the DMG is served from.
key_account=${DOTHEAR_UPDATE_KEY:-dotbrain}
downloads=${DOTHEAR_DOWNLOADS:-https://dothear.com/updates}
derived=$root/build/release
out=$derived/out/$version
archive=$out/dotHear.xcarchive
dmg=$out/dotHear-$version.dmg

resume=false
[[ $mode == --resume ]] && resume=true
if $resume && [[ ! -d $out/export/dotHear.app ]]; then
    print -u2 "Nothing to resume: there is no exported app in $out."
    exit 1
fi

# The team the Debug build already signs with.
team=${DOTHEAR_TEAM:-$(sed -n 's/.*DEVELOPMENT_TEAM: *//p' project.yml | head -1)}
if [[ $mode == --dev ]]; then
    identity="Apple Development"
    notarize=false
else
    identity="Developer ID Application"
    notarize=true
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

if ! $resume; then
step "Run the tests"
mkdir -p $out
# swift test rewrites the package's pins, so they are kept and put back.
pins=Packages/DotHearCore/Package.resolved
kept=$(mktemp -t dothear-pins)
cp $pins $kept
swift test --package-path Packages/DotHearCore >$out/test.log 2>&1 && passed=true || passed=false
cp $kept $pins
tail -1 $out/test.log
$passed || { print -u2 "The tests failed, so nothing was built. Full log: $out/test.log"; exit 1 }

step "Archive $version ($build)"
xcodegen generate >/dev/null
# Apple's own route: Xcode signs the archive itself, then exports it for the way it will be
# given out. An archive never carries get-task-allow, which Apple's notary refuses.
xcodebuild archive -project dotHear.xcodeproj -scheme dotHear -configuration Release \
    -derivedDataPath $derived -archivePath $archive \
    MARKETING_VERSION=$version CURRENT_PROJECT_VERSION=$build \
    CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM=$team \
    OTHER_CODE_SIGN_FLAGS=--timestamp \
    >$out/build.log 2>&1 || {
        grep -E "error:" $out/build.log | head -20 >&2 || true
        print -u2 "The archive failed. Full log: $out/build.log"
        exit 1
    }
grep -E "warning: .*sign" $out/build.log || true
fi

if $resume; then
    app=$out/export/dotHear.app
elif $notarize; then
    step "Export with $identity"
    # Xcode signs the app and everything inside it, Sparkle's helpers too.
    cat >$out/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>signingStyle</key><string>automatic</string>
    <key>teamID</key><string>$team</string>
</dict>
</plist>
PLIST
    xcodebuild -exportArchive -archivePath $archive -exportPath $out/export \
        -exportOptionsPlist $out/ExportOptions.plist >$out/export.log 2>&1 || {
            grep -E "error:" $out/export.log | head -20 >&2 || true
            print -u2 "The export failed. Full log: $out/export.log"
            exit 1
        }
    app=$out/export/dotHear.app
else
    app=$archive/Products/Applications/dotHear.app
fi
[[ -d $app ]] || { print -u2 "The build did not produce dotHear.app."; exit 1 }

step "Check the signature"
codesign --verify --deep --strict --verbose=2 $app 2>&1 | tail -2
# Every program in the app, the ones inside Sparkle too.
checked=0
for part in $app/**/*(.x); do
    [[ $(file -b $part) == *Mach-O* ]] || continue
    details=$(codesign -dv $part 2>&1)
    [[ $details == *"TeamIdentifier=$team"* ]] || { print -u2 "Not signed by team $team: $part"; exit 1 }
    [[ $details == *"(runtime)"* ]] || { print -u2 "No hardened runtime: $part"; exit 1 }
    [[ $details == *"Timestamp="* ]] || { print -u2 "No signing timestamp: $part"; exit 1 }
    entitlements=$(codesign -d --entitlements - $part 2>/dev/null) || { print -u2 "Can't read the signature: $part"; exit 1 }
    if [[ $entitlements == *get-task-allow* ]]; then print -u2 "Still has get-task-allow: $part"; exit 1; fi
    checked=$((checked + 1))
done
print "$checked programs signed by team $team"

# Apple's notary can take hours for a new account. The submission's id stays in the log, so
# --resume asks about that one instead of sending the file again.
notarize_file() {
    local log=$out/notary-${1:t}.log id=
    if $resume && [[ -f $log ]]; then id=$(sed -n 's/^ *id: //p' $log | head -1); fi
    if [[ -n $id ]]; then
        xcrun notarytool info $id --keychain-profile $profile | tee -a $log | tail -1
    else
        xcrun notarytool submit $1 --keychain-profile $profile --wait --timeout 30m | tee $log | tail -3 || true
    fi
    grep -q "status: Accepted" $log && return 0
    if grep -qE "status: (Invalid|Rejected)" $log; then
        print -u2 "Notarization didn't pass; see the log: xcrun notarytool log <id> --keychain-profile $profile"
        exit 1
    fi
    print -u2 "Apple's notary has not finished yet. Run again later: scripts/release.sh $version --resume"
    exit 3
}

if $notarize; then
    step "Notarize the app"
    $resume || ditto -c -k --keepParent $app $out/dotHear.zip
    notarize_file $out/dotHear.zip
    xcrun stapler staple $app
    spctl --assess --type execute --verbose=2 $app
fi

# A DMG already sent to Apple is kept as it is: a new one would not be the one they checked.
if $resume && [[ -f $out/notary-${dmg:t}.log ]]; then
    step "Keep the DMG already sent"
else
step "Pack the DMG"
# dmgbuild writes the window's look (the picture, where the icons sit, the disk's icon)
# without opening Finder. It is kept in the build folder, at one fixed version.
tool=$derived/venv/bin/dmgbuild
if [[ ! -x $tool ]]; then
    python3 -m venv $derived/venv
    $derived/venv/bin/pip install --quiet dmgbuild==1.6.5 2>>$out/build.log \
        || { print -u2 "Could not install dmgbuild. See $out/build.log"; exit 1 }
fi
$tool -s scripts/dmg/settings.py -D settings=$root/scripts/dmg/settings.py -D app=$app dotHear $dmg >/dev/null
codesign --force --sign $identity --timestamp $dmg
fi

if $notarize; then
    step "Notarize the DMG"
    notarize_file $dmg
    xcrun stapler staple $dmg
    spctl --assess --type open --context context:primary-signature --verbose=2 $dmg
fi

if $notarize; then
    step "Sign the update"
    # The feed the app reads at SUFeedURL. Sparkle takes an update only when this signature,
    # made with the private key in the Keychain, matches the public key inside the app.
    sign=$derived/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update
    [[ -x $sign ]] || { print -u2 "Sparkle's sign_update is missing: $sign"; exit 1 }
    signed=$($sign --account $key_account $dmg) \
        || { print -u2 "No update key for the account $key_account in the Keychain."; exit 1 }
    system=$(sed -n 's/.*macOS: *"\{0,1\}\([0-9.]*\).*/\1/p' project.yml | head -1)
    cat >$out/appcast.xml <<FEED
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>dotHear</title>
        <link>https://dothear.com</link>
        <item>
            <title>$version</title>
            <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
            <sparkle:version>$build</sparkle:version>
            <sparkle:shortVersionString>$version</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$system</sparkle:minimumSystemVersion>
            <sparkle:releaseNotesLink>https://dothear.com/changelog</sparkle:releaseNotesLink>
            <enclosure url="$downloads/${dmg:t}" type="application/octet-stream" $signed />
        </item>
    </channel>
</rss>
FEED
    xmllint --noout $out/appcast.xml
fi

# Not in this script: the upload of the DMG to Cloudflare storage, appcast.xml going on the
# site, and the git tag. They are done by hand, after the DMG has been opened and looked at.

step "Done"
print "DMG: $dmg ($(du -h $dmg | cut -f1))"
$notarize && print "Feed: $out/appcast.xml"
$notarize || print "Not notarized (--dev): it opens on this Mac only."
