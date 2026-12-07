#!/bin/zsh
# Construit mTRIM.app (ou mTRIM DEV.app avec DEV=1).
#   DEV=1        : édition de développement (fr.stephan.mtrim.dev), dans le dossier du projet, non installée.
#   NO_INSTALL=1 : ne pas installer.
set -euo pipefail
cd "$(dirname "$0")"

TOOLS=/Volumes/SKYRIM/TOOLS
VERSION="${VERSION:-$( (git tag --list 'v[0-9]*' --sort=-v:refname 2>/dev/null || true) | head -1 | sed 's/^v//')}"
VERSION="${VERSION:-1.0.0}"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

if [ -n "${DEV:-}" ]; then
  APP="mTRIM DEV.app"
  ID="fr.stephan.mtrim.dev"
  NAME="mTRIM DEV"
  OPT=(-Onone -g)
else
  APP="mTRIM.app"
  ID="fr.stephan.mtrim"
  NAME="mTRIM"
  OPT=(-O)
fi
DEST="${MTRIM_INSTALL_DIR:-$HOME/Applications/Applications Personnelles}"

# Fichiers communs Socle + mise à jour automatique
for f in Socle.swift TitleBand.swift InterfaceZoom.swift; do
  [ -f "$TOOLS/DESIGN/Socle/swift/$f" ] && cp "$TOOLS/DESIGN/Socle/swift/$f" "Sources/$f"
done
for f in Updater.swift UpdaterView.swift; do
  [ -f "/Volumes/OWC 6To/TAF/DEV/_TOOLS/shared/$f" ] && cp "/Volumes/OWC 6To/TAF/DEV/_TOOLS/shared/$f" "Sources/$f"
done

# Police Atkinson Hyperlegible Next (OFL) si présente dans CAREERDeSK ou Socle
mkdir -p Resources/Fonts
setopt nullglob
for srcDir in "/Volumes/OWC 6To/TAF/DEV/APPLICATIONS/CAREERDeSK/assets/fonts" "$TOOLS/DESIGN/Socle/fonts"; do
  if [ -d "$srcDir" ]; then
    for f in "$srcDir"/AtkinsonHyperlegibleNext*.ttf "$srcDir"/AtkinsonHyperlegibleNext*.otf; do
      cp "$f" Resources/Fonts/
    done
  fi
done
unsetopt nullglob

rm -rf "${APP:?}" build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts" "$APP/Contents/Helpers" build

swiftc $OPT -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
  -module-cache-path /tmp/mtrim-module-cache \
  -framework AppKit -framework SwiftUI -framework AVFoundation -framework Speech -framework Accelerate -framework CoreText \
  -o "$APP/Contents/MacOS/mTRIM" Sources/*.swift

# ffmpeg / ffprobe LGPL statiques (script de mSLICE, sources locales) : jamais ceux de Homebrew,
# liés à des bibliothèques absentes des autres Mac.
"/Volumes/OWC 6To/TAF/DEV/APPLICATIONS/mSLICE/ffmpeg/build_ffmpeg.sh"
for bin in ffmpeg ffprobe; do
  cp "$HOME/Library/Caches/mSLICE-ffmpeg/out/bin/$bin" "$APP/Contents/Helpers/$bin"
  if otool -L "$APP/Contents/Helpers/$bin" | tail -n +2 | grep -qvE '^[[:space:]]+(/usr/lib/|/System/)'; then
    echo "$bin dépend de bibliothèques hors macOS : build refusé." >&2
    exit 1
  fi
done
mkdir -p "$APP/Contents/Resources/Licenses"
cp licenses/* LICENSE THIRD_PARTY_LICENSES.md "$APP/Contents/Resources/Licenses/"

sed -e "s/__ID__/$ID/g" -e "s/__NAME__/$NAME/g" -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/Fonts/* "$APP/Contents/Resources/Fonts/" 2>/dev/null || true
[ -f assets/mTRIM.icns ] && cp assets/mTRIM.icns "$APP/Contents/Resources/AppIcon.icns"

rm -rf build

# Signature stable Developer ID (sign_app.sh)
SIGN="/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_app.sh"
if [ -x "$SIGN" ]; then
  "$SIGN" "$APP"
else
  codesign --force --deep -s - "$APP"
fi

if [ -n "${DEV:-}" ] || [ -n "${NO_INSTALL:-}" ]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$APP" >/dev/null 2>&1 || true
fi

echo "OK : $APP"

if [ -z "${DEV:-}" ] && [ -z "${NO_INSTALL:-}" ]; then
  mkdir -p "$DEST"
  osascript -e "tell application id \"$ID\" to quit" 2>/dev/null || true
  rm -rf "${DEST:?}/${APP:?}"
  cp -R "$APP" "$DEST/"
  echo "Installée : $DEST/$APP"
fi
