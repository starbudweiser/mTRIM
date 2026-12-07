# mTRIM

## About

**mTRIM** is a native macOS app written in Swift that removes silences, filler words and bad takes locally on your Mac, and exports a ready-to-edit timeline for Final Cut Pro, DaVinci Resolve and Adobe Premiere Pro, or an assembled video/audio file. Part of the **DESKTOP MAC TOOLKIT**.

- **Authors:** Starbudweiser & Gemini (Google), based upon Benjamin Code AutoTrim
- **License:** MIT © 2026 Starbudweiser
- **Disclaimer:** Provided as is, without warranty. Inspired by AutoTrim, not affiliated with its authors.
- **Third party:** bundled ffmpeg (LGPL), see [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
- See also **About mTRIM** in the app menu.

## Fonctionnalités

- **Silences** : mesure du niveau sonore toutes les 25 ms par rapport au bruit de fond, curseurs instantanés (seuil en dB, durée minimale, respiration gardée de chaque côté).
- **Tics de langage et prises ratées** : transcription 100 % locale (moteur Apple sur l'appareil par défaut, ou Whisper local via `whisper-cli` en option), puces de tics configurables, clic dans le texte pour restaurer ou recouper un passage.
- **Multicam** : synchronisation audio multi-pistes par corrélation croisée (`Accelerate` / `vDSP`) autour de la piste maître.
- **Aperçu temps réel** : lecture avec saut automatique des coupes (`S`), raccourcis `K` (Garder), `X` (Couper), `←` / `→` (image par image), `⌘Z` (Annuler).
- **Exports** :
  - **Final Cut Pro & DaVinci Resolve** : FCPXML 1.11 non destructif (timeline unique, pistes multicam liées, marqueurs de coupe en option).
  - **Adobe Premiere Pro** : XMEML v4 (`.xml`).
  - **Vidéo / audio assemblé** : FFmpeg avec encodage matériel VideoToolbox (H.264, HEVC, ProRes 422 ou WAV PCM). Les fichiers d'origine ne sont jamais modifiés.
- **Interface** : Flat Mat (sombre `#131316` et clair sable `#ece3d0`), police très lisible Atkinson Hyperlegible Next incluse, taille du texte (`100` à `150 %`), zoom d'interface (`90` à `150 %`, `⌥+` / `⌥−` / `⌥0`), quatre langues (français, anglais, espagnol, italien), mise à jour automatique.

## Construire

```bash
DEV=1 ./build_app.sh          # mTRIM DEV.app (fr.stephan.mtrim.dev, non installée)
./build_app.sh                # mTRIM.app, installée dans ~/Applications/Applications Personnelles
```

Essais sans fenêtre :

```bash
"./mTRIM DEV.app/Contents/MacOS/mTRIM" --check-l10n
"./mTRIM DEV.app/Contents/MacOS/mTRIM" --selftest <fichier.mp4>
```

## Support / Soutenir

mTRIM est gratuit et open source. Si l'outil vous sert, vous pouvez soutenir le projet : https://github.com/sponsors/starbudweiser
