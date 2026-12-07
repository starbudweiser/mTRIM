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
mTRIM $VERSION: ffmpeg est maintenant inclus dans l'application : les versions précédentes ne pouvaient pas ouvrir de fichier sur un Mac sans Homebrew. Multicam : le décalage entre pistes est appliqué dans le bon sens. Un silence coupé peut de nouveau être restauré. Les exports gèrent le 29,97 i/s et le timecode de départ des rushes. Nouveau réglage « Taille du texte » (100 à 150 %). La mise à jour attend la fin d'un export ou d'une transcription.

SHA-256: \`$SHA\`
<!-- notes:en -->
mTRIM $VERSION: ffmpeg now ships inside the app: earlier versions could not open any file on a Mac without Homebrew. Multicam: the offset between tracks is applied in the right direction. A cut silence can be restored again. Exports handle 29.97 fps and the clips' start timecode. New “Text size” setting (100 to 150%). Updates wait until an export or transcription has finished.

SHA-256: \`$SHA\`
<!-- notes:es -->
mTRIM $VERSION: ffmpeg ahora va incluido en la app: las versiones anteriores no podían abrir archivos en un Mac sin Homebrew. Multicámara: el desfase entre pistas se aplica en el sentido correcto. Un silencio cortado se puede volver a restaurar. Las exportaciones admiten 29,97 fps y el código de tiempo inicial. Nuevo ajuste «Tamaño del texto» (100 a 150 %). La actualización espera a que termine la exportación o la transcripción.

SHA-256: \`$SHA\`
<!-- notes:it -->
mTRIM $VERSION: ffmpeg ora è incluso nell’app: le versioni precedenti non potevano aprire file su un Mac senza Homebrew. Multicam: lo scarto tra le tracce è applicato nel verso giusto. Un silenzio tagliato si può di nuovo ripristinare. Le esportazioni gestiscono 29,97 fps e il timecode iniziale. Nuova impostazione «Dimensione del testo» (100-150%). L’aggiornamento attende la fine di un’esportazione o trascrizione.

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
