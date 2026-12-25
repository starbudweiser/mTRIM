"""mTRIM, document « Présentation » (FR | EN)."""
from socle_pdf import *

d = Doc("presentation", ("Présentation", "Overview"), "cover-presentation.jpg")
d.cover(("Retirer les silences, les tics de langage et les prises ratées sur votre Mac, puis finir le montage dans votre logiciel habituel.",
         "Remove silences, filler words and retakes on your Mac, then finish the edit in your usual software."))
d.toc()

d.opener("1", ("Pourquoi mTRIM", "Why mTRIM"),
         ("Avant de monter une interview, un podcast ou un tutoriel, il faut enlever les blancs. mTRIM les repère et vous laisse décider.",
          "Before you edit an interview, a podcast or a tutorial, the dead air has to go. mTRIM finds it and lets you decide."),
         "why.jpg", ("Présentation", "Overview"))

d.add(title(("Présentation", "Overview"), ("Ce que fait mTRIM", "What mTRIM does")) +
      cards([("Silences", "Le niveau sonore est mesuré toutes les 25 ms. Trois curseurs règlent le seuil, la durée minimale et la respiration gardée autour de la parole.",
              "Silences", "Sound level is measured every 25 ms. Three sliders set the threshold, the minimum length and the breathing room kept around speech."),
             ("Tics et prises ratées", "La parole est transcrite sur le Mac, avec le moteur d'Apple ou avec Whisper. Les tics et les phrases recommencées sont marqués sur la timeline.",
              "Fillers and retakes", "Speech is transcribed on the Mac, with Apple's engine or with Whisper. Filler words and restarted sentences are marked on the timeline."),
             ("Plusieurs pistes", "Caméras et micro externe s'alignent d'après leur son. Les coupes de la piste maître valent pour toutes.",
              "Several tracks", "Cameras and an external mic are lined up by their sound. Cuts from the master track apply to all of them."),
             ("Sorties", "Une timeline pour Final Cut Pro, DaVinci Resolve ou Premiere Pro, ou un fichier vidéo ou audio déjà monté.",
              "Outputs", "A timeline for Final Cut Pro, DaVinci Resolve or Premiere Pro, or an assembled video or audio file.")]),
      ("Présentation", "Overview"))

d.add(title(("Atelier", "Workspace"), ("La fenêtre principale", "The main window")) +
      shot("principale", ("Fichiers de test synthétiques. À gauche les rushes, au centre le lecteur et la timeline, à droite les réglages de coupe et l'export.",
                          "Synthetic test files. Clips on the left, player and timeline in the middle, cut settings and export on the right.")),
      ("Présentation", "Overview"))

d.opener("2", ("Comment ça marche", "How it works"),
         ("On dépose les fichiers, on règle les coupes, on vérifie à la lecture, on exporte.",
          "Drop the files, tune the cuts, check them in playback, export."),
         "how.jpg", ("Fonctionnement", "How it works"), right=True)

d.add(title(("Fonctionnement", "How it works"), ("En quatre étapes", "In four steps")) +
      steps([("<b>Ouvrir les rushes.</b> Glissez-les dans la fenêtre ou tapez ⌘O. L'analyse du niveau sonore démarre seule et les silences apparaissent.",
              "<b>Open the clips.</b> Drag them into the window or press ⌘O. The sound level analysis starts by itself and the silences show up."),
             ("<b>Analyser la parole.</b> Un bouton lance la transcription, pour repérer les tics et les prises recommencées.",
              "<b>Analyze speech.</b> One button starts transcription, which finds filler words and restarted takes."),
             ("<b>Relire.</b> La lecture saute les coupes. Un clic sur la timeline ou dans le texte rend un passage.",
              "<b>Review.</b> Playback skips the cuts. A click on the timeline or in the transcript brings a passage back."),
             ("<b>Exporter.</b> Choisissez FCP, Resolve, Premiere ou Vidéo. Vos fichiers d'origine restent tels quels.",
              "<b>Export.</b> Pick FCP, Resolve, Premiere or Video. Your original files stay as they were.")]),
      ("Fonctionnement", "How it works"))

d.opener("3", ("En bref", "At a glance"),
         ("La fiche technique et les limites.", "Specifications and limits."),
         "brief.jpg", ("En bref", "At a glance"))

d.add(title(("En bref", "At a glance"), ("Fiche technique", "Facts and limits")) +
      table((["Sujet", "Détail"], ["Topic", "Detail"]),
            [(["Version", "1.2.1, licence MIT"], ["Version", "1.2.1, MIT license"]),
             (["Système", "macOS 14 ou plus, Apple Silicon"], ["System", "macOS 14 or later, Apple Silicon"]),
             (["Langues", "français, anglais, espagnol, italien"], ["Languages", "French, English, Spanish, Italian"]),
             (["Moteurs", "ffmpeg et ffprobe (LGPL, inclus), reconnaissance vocale Apple, Whisper en option"], ["Engines", "ffmpeg and ffprobe (LGPL, bundled), Apple speech recognition, optional Whisper"]),
             (["Exports", "FCPXML 1.11, XMEML v4, H.264, HEVC, ProRes 422, WAV"], ["Exports", "FCPXML 1.11, XMEML v4, H.264, HEVC, ProRes 422, WAV"])]) +
      h3(("Limites", "Limits")) +
      bullets([("La détection des prises ratées compare les débuts de phrases voisines : relisez ses propositions.", "Retake detection compares the openings of neighbouring sentences, so check what it suggests."),
               ("La transcription peut manquer des hésitations, surtout les plus brèves.", "Transcription can miss hesitations, especially very short ones."),
               ("La synchronisation multicam cherche un décalage de 30 secondes au plus, sur les 5 premières minutes.", "Multicam sync looks for an offset of up to 30 seconds, within the first 5 minutes."),
               ("L'export vidéo direct ne porte que sur le rush affiché.", "Direct video export covers only the clip on screen.")]),
      ("En bref", "At a glance"))

d.chapter("4", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mTRIM fait partie du DESKTOP MAC TOOLKIT.", "mTRIM is part of the DESKTOP MAC TOOLKIT.") +
      text(["mTRIM est publié sous <b>licence MIT</b>, en l'état et sans garantie. Il est inspiré d'AutoTrim de Benjamin Code, sans lien avec ses auteurs. Code source : <b>github.com/starbudweiser/mTRIM</b>."],
           ["mTRIM is released under the <b>MIT license</b>, as is and without warranty. It is inspired by Benjamin Code's AutoTrim and is not affiliated with its authors. Source code: <b>github.com/starbudweiser/mTRIM</b>."], tags=True) +
      note(("♥ Soutenir le projet : facultatif, aucune fonction n'est bloquée. github.com/sponsors/starbudweiser",
            "♥ Support the project: optional, no feature is locked. github.com/sponsors/starbudweiser")) +
      stats([("4", ("sorties de montage", "export targets")), ("4", ("langues", "languages")), ("25 ms", ("pas de mesure du son", "sound measurement step"))]),
      ("Licence", "License"))
