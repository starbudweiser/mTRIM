# Architecture — mTRIM

## 1. Principes
- **100 % local sur macOS (Apple Silicon, macOS 14+ / SpeechAnalyzer macOS 26)** : aucun fichier envoyé sur le réseau, les originaux ne sont jamais modifiés.
- **Interface Flat Mat Design (Socle)** : surfaces mates opaques (`#131316` / `#ece3d0`), filets 0,5 px, aucun dégradé (règle 01/12/2026), accent bleu (`#0a84ff` sombre / `#0369a1` clair sable), lettre `m` couleur sarcelle (`#2dd4bf` / `#0f766e`), fenêtre 1280 × 780 (min 1120 × 680) centrée au lancement, 4 langues (`fr`, `en`, `es`, `it`).
- **Lisibilité & Zoom d'interface (obligatoires, 03/12/2026)** :
  - **Police très lisible** : **Atkinson Hyperlegible Next** (OFL) embarquée dans `Resources/Fonts/`, activable dans Réglages ▸ Apparence et langue (`CTFontManagerRegisterFontsForURL`).
  - **Taille de l'interface** : `InterfaceZoom.swift` (copié depuis Socle par `build_app.sh`), paliers `90 / 100 / 115 / 130 / 150 %`, `ZoomableWindow` + `ZoomedContent` (netteté native via `backingScaleFactor`), raccourcis `⌥+` / `⌥−` / `⌥0` (et `⌘+` / `⌘−` / `⌘0`), menu **Présentation**.
- **Base technique inspirée de mSLICE** : `swiftc` direct via `build_app.sh` (éditions `mTRIM DEV.app` avec `fr.stephan.mtrim.dev` et `mTRIM.app` avec `fr.stephan.mtrim`), `ffmpeg` / `ffprobe` LGPL embarqués ou partagés depuis le cache local, mise à jour automatique (`Updater.swift` / `UpdaterView.swift`), fenêtre « À propos » conforme à `AboutWindow.swift`.

## 2. Modules (`Sources/`)
| Fichier | Rôle |
| --- | --- |
| `Main.swift` | Point d'entrée `AppDelegate`, menus macOS, raccourcis, fenêtre principale centrée (`1280×780`), fenêtre Réglages, fenêtre À propos. |
| `Theme.swift` | Jetons Flat Mat Design (sombre `#131316` / clair sable `#ece3d0`), composants (`Card`, `FlatButton`, `Chip`, `Tag`, `Segmented`, `FlatSlider`, `SelectableSurface`). |
| `L10n.swift` | Localisation complète `fr`, `en`, `es`, `it`, sélection automatique selon la langue système (repli `en`), test `--check-l10n`. |
| `Tools.swift` / `MediaInfo.swift` | Résolution de `ffmpeg` / `ffprobe` (embarqués `Contents/Helpers`, sinon cache mSLICE / PATH), lecture des métadonnées (durée, fps, résolution, pistes audio/vidéo, timecode de départ). |
| `Model.swift` | `AppModel`, `RushDoc`, `CutRegion` (`silence`, `filler`, `repetition`, `manual`, avec `keptOverride`), `KeptSegment`, `TranscriptWord`, `MulticamGroup`, pile `Undo` (`⌘Z`). |
| `Loudness.swift` | Profil RMS toutes les 25 ms via `ffmpeg` (mono 8 kHz f32le en flux), estimation automatique du bruit de fond (`floorDB` / `peakDB`), recalcul instantané des silences quand l'utilisateur bouge Seuil / Durée mini / Respiration. |
| `Transcription.swift` | Protocole `Transcriber` avec deux moteurs : (1) `SpeechAnalyzerTranscriber` (natif macOS 26, horodatage par mot, zéro téléchargement) ; (2) `WhisperTranscriber` optionnel (exécutable/modèle GGML local géré dans Réglages). |
| `Detectors.swift` | Détection des **tics de langage** (liste configurable par langue : `euh`, `hum`, `du coup`, `en fait`…) et des **répétitions / prises ratées** (similarité de préfixes de phrases consécutives dans une fenêtre de temps, conservation de la dernière prise complète). |
| `MulticamSync.swift` | Synchronisation audio multi-pistes par corrélation croisée FFT (`Accelerate` / `vDSP`) sur enveloppes 100 Hz pour calculer les décalages (offset en secondes) par rapport à la piste maître. |
| `Player.swift` | Lecteur `AVPlayer` + aperçu temps réel **Sauter les coupes** (`addPeriodicTimeObserver` qui saute instantanément les régions coupées actives). |
| `Timeline.swift` | Vue `NSView` CoreGraphics haute performance : règle temporelle, vignettes vidéo (`Filmstrip`), forme d'onde (`WaveformPeaks`), zones hachurées/colorées (silences rouge, tics ambre, répétitions violet), clic/glisser pour basculer une coupe ou déplacer la tête de lecture. |
| `MainView.swift` | Mise en page 3 colonnes (barre de titre 48 px, colonne Rushes 236 px, centre Lecteur + Transport + Timeline, colonne droite 324 px avec onglets `Coupes` / `Texte` / `Multicam` et barre d'export unique), état vide, feuille d'options d'export. |
| `ExportNLE.swift` | Générateurs natifs **sans dépendance externe** : **FCPXML 1.11** (Final Cut Pro & DaVinci Resolve, timeline unique + multicam synchronisé + marqueurs optionnels), **Premiere Pro XMEML v4** (`.xml`, pistes vidéo/audio liées). |
| `ExportVideo.swift` | Export direct vidéo/audio via `ffmpeg` (`filter_complex` `trim`/`atrim`/`concat`, encodage matériel VideoToolbox H.264/HEVC/ProRes ou copie rapide) avec barre de progression et annulation. |
| `SettingsAbout.swift` | Fenêtre Réglages (Général, Transcription, Mises à jour) et fenêtre À propos conforme au modèle Socle (`Starbudweiser & Gemini (Google) - Based upon Benjamin Code AutoTrim`, lien `♥ Soutenir le projet`). |

## 3. Flux de données
1. **Import** : glisser-déposer ou `⌘O` → `MediaInfo.probe()` (ffprobe) + extraction asynchrone des pics audio (`WaveformPeaks`), vignettes (`Filmstrip`) et profil sonore (`LoudnessProfile`).
2. **Analyse** :
   - Silences : recalcul instantané (< 5 ms) depuis `LoudnessProfile` à chaque mouvement des curseurs.
   - Transcription (à la demande ou automatique) : `SpeechAnalyzer` (ou `Whisper` local) → `[TranscriptWord]` → `Detectors` identifie tics + répétitions.
   - Multicam (si ≥ 2 fichiers liés) : `MulticamSync` aligne les pistes sur la piste maître.
3. **Fusion des coupes** : `CutPlanner.resolve()` fusionne les régions actives (`silences ∪ tics ∪ répétitions ∪ manuelles − gardées`), applique la marge de respiration (`padding`) et produit la liste finale `[KeptSegment]`.
4. **Aperçu & édition** : lecture avec saut automatique des coupes, raccourcis `K` (Garder) / `X` (Couper), clic sur les mots dans `Texte`, annulation `⌘Z`.
5. **Export** :
   - **FCPXML / Resolve / Premiere XML** : génération instantanée d'une timeline unique non destructive pointant vers les rushes d'origine.
   - **Vidéo / Audio direct** : encodage `ffmpeg` vers un nouveau fichier (aucun original modifié).

## 4. Build, tests et distribution
- `DEV=1 ./build_app.sh` → `mTRIM DEV.app` (`fr.stephan.mtrim.dev`, non installée, désenregistrée de LaunchServices).
- `./build_app.sh` → `mTRIM.app` (`fr.stephan.mtrim`, signée avec `sKYCRASH Local Signing`, installée dans `~/Applications/Applications Personnelles`).
- Tests intégrés sans fenêtre : `--check-l10n`, `--selftest <fichier>` (silences, détection tics/répétitions, génération FCPXML + XMEML valides, export vidéo).
