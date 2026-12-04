#!/bin/bash
# Publie une version de mTRIM : compile (Apple Silicon), signe Developer ID, notarise, agrafe, crée la release GitHub vX.Y.Z.
# Usage : ./release.sh 1.0.0
#   NO_PUBLISH=1   : compile et notarise seulement ; le paquet reste dans ~/Library/Caches/mTRIM-release/<version>/
#   PUBLISH_ONLY=1 : publie le paquet déjà préparé
#   REPUBLISH=1    : remplace une release existante
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:?Usage : ./release.sh <version>}"
TAG="v$VERSION"
TOOLS="/Volumes/OWC 6To/TAF/DEV/_TOOLS"
OUT="$HOME/Library/Caches/mTRIM-release/$VERSION"
ZIP="$OUT/mTRIM-$VERSION-macOS-arm64.zip"

[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "Modifications non commitées : commitez d'abord." >&2; exit 1; }
if git rev-parse "$TAG" >/dev/null 2>&1 && [ -z "${REPUBLISH:-}" ]; then
  echo "$TAG existe déjà (REPUBLISH=1 pour remplacer cette release)." >&2
  exit 1
fi

if [ -z "${PUBLISH_ONLY:-}" ]; then
  rm -rf "${OUT:?}"
  mkdir -p "$OUT"
  VERSION="$VERSION" NO_INSTALL=1 ./build_app.sh
  DIST="$OUT/notarized" "$TOOLS/notarize_app.sh" "$PWD/mTRIM.app"
  /usr/bin/ditto -c -k --keepParent "$OUT/notarized/mTRIM.app" "$ZIP"
  (cd "$OUT" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
  SHA="$(awk '{print $1}' "$ZIP.sha256")"
  cat > "$OUT/notes.md" <<EOF
<!-- notes:fr -->
mTRIM $VERSION : correction de l'export vidéo direct avec FFmpeg 8 (remplacement de -filter_complex_script par -filter_complex / -/filter_complex).

SHA-256 : \`$SHA\`
<!-- notes:en -->
mTRIM $VERSION: fixed direct video export with FFmpeg 8 (replaced -filter_complex_script with -filter_complex / -/filter_complex).

SHA-256: \`$SHA\`
<!-- notes:es -->
mTRIM $VERSION: corrección de la exportación de vídeo directo con FFmpeg 8 (sustitución de -filter_complex_script por -filter_complex / -/filter_complex).

SHA-256: \`$SHA\`
<!-- notes:it -->
mTRIM $VERSION: correzione dell'esportazione video diretta con FFmpeg 8 (sostituzione di -filter_complex_script con -filter_complex / -/filter_complex).

SHA-256: \`$SHA\`
EOF
  rm -rf "${PWD:?}/mTRIM.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$OUT/notarized/mTRIM.app" >/dev/null 2>&1 || true
  rm -rf "$OUT/notarized"
fi

[ -f "$ZIP" ] && [ -f "$ZIP.sha256" ] && [ -f "$OUT/notes.md" ] || { echo "Paquet introuvable dans $OUT." >&2; exit 1; }
if [ -n "${NO_PUBLISH:-}" ]; then echo "Paquet prêt (non publié) : $ZIP"; exit 0; fi

git tag -a "$TAG" -m "mTRIM $VERSION" 2>/dev/null || true
git push origin main
git push origin "$TAG" 2>/dev/null || true
if [ -n "${REPUBLISH:-}" ]; then
  gh release upload "$TAG" "$ZIP" "$ZIP.sha256" --clobber
  gh release edit "$TAG" --notes-file "$OUT/notes.md"
else
  gh release create "$TAG" "$ZIP" "$ZIP.sha256" --title "mTRIM $VERSION" --notes-file "$OUT/notes.md"
fi
echo "OK : release $TAG publiée"
