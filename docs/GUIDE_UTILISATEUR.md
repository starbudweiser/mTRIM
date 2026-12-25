# mTRIM, guide utilisateur

Version 1.2.1, macOS 14 ou plus, Apple Silicon.

mTRIM retire les silences, les tics de langage et les prises ratées de vos rushes, sur le Mac. Il exporte ensuite une timeline pour Final Cut Pro, DaVinci Resolve ou Premiere Pro, ou un fichier vidéo ou audio monté. Vos fichiers d'origine ne sont pas modifiés.

## Installation

Téléchargez l'archive sur la [page des versions](https://github.com/starbudweiser/mTRIM/releases), décompressez-la et placez mTRIM dans le dossier Applications.

## Ouvrir des rushes

Glissez les fichiers dans la fenêtre, cliquez sur « Choisir des fichiers » ou tapez ⌘O. Formats annoncés : MOV, MP4, MKV, MXF, ProRes, WAV, MP3, M4A.

![Écran de départ](img/accueil-fr.png)

L'analyse du niveau sonore démarre à l'ouverture.

## La fenêtre principale

![Fenêtre principale](img/principale-fr.png)

- À gauche, la liste des rushes avec la part retirée.
- Au centre, le lecteur, les boutons de transport et la timeline.
- À droite, les onglets Coupes, Texte et Multicam, puis l'export.

## Silences

| Curseur | Effet | Plage (défaut) |
| --- | --- | --- |
| Seuil | Sous ce niveau, le son compte comme un silence | −52 à −24 dB (−38) |
| Durée mini | Les silences plus courts restent | 0,15 à 1,20 s (0,35) |
| Respiration | Marge gardée de chaque côté de la parole | 0 à 0,40 s (0,12) |

Les réglages valent pour tous les rushes ouverts.

## Tics et prises ratées

1. Dans « Coupes », choisissez la langue : Auto, FR, EN, ES ou IT.
2. Activez les mots à couper (puces) et, si vous voulez, les sons d'hésitation.
3. Cliquez sur « Analyser la parole ».

Une prise ratée est repérée quand une phrase est suivie, après une pause d'au moins 0,45 s et dans les 18 secondes, d'une phrase qui commence de la même façon. La première est coupée. La transcription peut manquer des hésitations très brèves.

## Relire et corriger

L'onglet Texte liste les tics et les prises coupés. Un clic sur une ligne rend le passage, un second le recoupe.

![Onglet Texte](img/texte-fr.png)

Sur la timeline, un clic sur une zone colorée la restaure ou la recoupe.

| Touche | Action |
| --- | --- |
| Espace | Lecture ou pause |
| S | Sauter ou non les coupes à la lecture |
| K | Garder le passage coupé sous la tête de lecture |
| X | Couper une seconde autour de la tête de lecture |
| ← → | Image précédente ou suivante |
| ⌘Z | Annuler une coupe ou une restauration |
| ⌘/ | Afficher les raccourcis |

## Multicam

![Onglet Multicam](img/multicam-fr.png)

Ouvrez au moins deux fichiers, allez dans « Multicam » et cliquez sur « Synchroniser les pistes ». Un clic sur une piste en fait la piste maître : ses coupes s'appliquent à toutes. La synchronisation cherche un décalage de 30 secondes au plus, sur les 5 premières minutes. À l'export, seules les portions présentes dans toutes les pistes sont gardées.

## Exporter

![Options d'export](img/export-fr.png)

| Cible | Fichier |
| --- | --- |
| FCP, Resolve | FCPXML 1.11, avec marqueurs de coupe en option |
| Premiere | XMEML v4 (.xml) |
| Vidéo | H.264, HEVC, ProRes 422 ou WAV (WAV pour un rush audio) |

Le bouton d'export (ou ⌘E) propose le nom du rush suivi de `_mTRIM`. L'export vidéo direct porte sur le rush affiché et peut être annulé.

## Réglages (⌘,)

![Réglages](img/reglages-fr.png)

- Général : thème, police très lisible, taille du texte (100 à 150 %), taille de l'interface (90 à 150 %, ⌥+, ⌥−, ⌥0).
- Transcription : moteur Apple (par défaut, demande l'autorisation de reconnaissance vocale) ou Whisper (`whisper-cli` et un modèle GGML, que l'appli peut installer et télécharger, 547 Mo).
- Mises à jour : recherche d'une nouvelle version.

La langue de l'appli suit celle du système (français, anglais, espagnol, italien).

## Vie privée

La transcription et le montage se font sur le Mac. Le réseau sert aux mises à jour et, à votre demande, à installer Whisper.

## Licence

MIT, © 2026 Starbudweiser. Inspiré d'AutoTrim de Benjamin Code, sans lien avec ses auteurs. ffmpeg (LGPL) est inclus. [Soutenir le projet](https://github.com/sponsors/starbudweiser) reste facultatif.
