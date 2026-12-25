"""mTRIM, document « Guide d'utilisation » (FR | EN)."""
from socle_pdf import *

d = Doc("guide", ("Guide d'utilisation", "User Guide"), "cover-guide.jpg")
d.cover(("Ouvrir des rushes, régler les coupes, relire, synchroniser plusieurs pistes et exporter.",
         "Open clips, tune the cuts, review them, sync several tracks and export."))
d.toc()

# 1
d.opener("1", ("Ouvrir ses rushes", "Opening clips"),
         ("Installation, premier écran et fenêtre principale.", "Installation, first screen and main window."),
         "import.jpg", ("Rushes", "Clips"))

d.add(title(("Rushes", "Clips"), ("Premier lancement", "First launch")) +
      shot("accueil", ("L'écran de départ.", "The start screen.")) +
      text(["mTRIM demande un Mac Apple Silicon sous macOS 14 ou plus. Téléchargez l'archive sur la page des versions du dépôt GitHub, décompressez-la et placez l'application dans le dossier Applications.",
            "Glissez vos fichiers dans la fenêtre, cliquez sur <b>Choisir des fichiers</b> ou tapez ⌘O. Formats annoncés : MOV, MP4, MKV, MXF, ProRes, WAV, MP3 et M4A."],
           ["mTRIM needs an Apple Silicon Mac running macOS 14 or later. Download the archive from the releases page of the GitHub repository, unzip it and put the app in your Applications folder.",
            "Drag your files into the window, click <b>Choose Files</b> or press ⌘O. Listed formats: MOV, MP4, MKV, MXF, ProRes, WAV, MP3 and M4A."]),
      ("Rushes", "Clips"))

d.add(title(("Atelier", "Workspace"), ("La fenêtre principale", "The main window")) +
      shot_marked("principale", [(13, 54), (30, 27), (((21, 62), (21, 61))), (30, 80), (72, 12), (70, 93)],
            [("Liste des rushes, avec durée, poids et part retirée.", "Clip list, with length, size and share removed."),
             ("Lecteur. La pastille indique si l'image affichée est gardée ou coupée.", "Player. The pill tells whether the current frame is kept or cut."),
             ("Lecture, coupe précédente ou suivante, Sauter les coupes, Garder, Couper.", "Playback, previous or next cut, Skip cuts, Keep, Cut."),
             ("Timeline : vignettes, forme d'onde et passages coupés.", "Timeline: thumbnails, waveform and cut passages."),
             ("Onglets Coupes, Texte et Multicam.", "Cuts, Text and Multicam tabs."),
             ("Cible d'export et bouton d'export. Le bouton voisin ouvre les options.", "Export target and export button. The button beside it opens the options.")]),
      ("Rushes", "Clips"))

# 2
d.opener("2", ("Régler les coupes", "Tuning the cuts"),
         ("Silences, tics de langage, prises ratées et coupes à la main.", "Silences, filler words, retakes and manual cuts."),
         "cuts.jpg", ("Coupes", "Cuts"), right=True)

d.add(title(("Coupes", "Cuts"), ("Les silences", "Silences")) +
      table((["Curseur", "Effet", "Plage (défaut)"], ["Slider", "Effect", "Range (default)"]),
            [(["Seuil", "Sous ce niveau, le son compte comme un silence", "−52 à −24 dB (−38)"], ["Threshold", "Below this level, sound counts as silence", "−52 to −24 dB (−38)"]),
             (["Durée mini", "Les silences plus courts restent", "0,15 à 1,20 s (0,35)"], ["Min length", "Shorter silences stay", "0.15 to 1.20 s (0.35)"]),
             (["Respiration", "Marge gardée de chaque côté de la parole", "0 à 0,40 s (0,12)"], ["Padding", "Margin kept on each side of speech", "0 to 0.40 s (0.12)"])]) +
      text(["Les curseurs agissent tout de suite et sur tous les rushes ouverts. La carte affiche le bruit de fond mesuré sur le rush. Chaque famille de coupes a son interrupteur."],
           ["The sliders take effect at once, on every open clip. The card shows the noise floor measured on the clip. Each kind of cut has its own switch."]) +
      title(("Parole", "Speech"), ("Tics et prises ratées", "Fillers and retakes")) +
      text(["Choisissez la langue (Auto, FR, EN, ES, IT), puis <b>Analyser la parole</b>. Les puces désignent les mots à couper et un interrupteur ajoute les sons d'hésitation (euh, um, hmm).",
            "Une prise ratée est repérée quand une phrase est suivie, après une pause d'au moins 0,45 s et dans les 18 secondes, d'une phrase qui commence de la même façon. mTRIM coupe la première."],
           ["Pick the language (Auto, FR, EN, ES, IT), then <b>Analyze Speech</b>. The chips choose which words to cut, and a switch adds hesitation sounds (euh, um, hmm).",
            "A retake is detected when a sentence is followed, after a pause of at least 0.45 s and within 18 seconds, by one that starts the same way. mTRIM cuts the first."]),
      ("Coupes", "Cuts"))

d.add(title(("Texte", "Text"), ("Relire la transcription", "Reviewing the transcript")) +
      shot("texte", ("L'onglet Texte liste les tics et les prises coupés. Le moteur utilisé est indiqué en haut.",
                     "The Text tab lists the fillers and retakes that are cut. The engine in use is shown at the top.")) +
      text(["Cherchez un mot, puis cliquez sur une ligne barrée pour rendre le passage à la timeline. Un second clic le recoupe."],
           ["Search for a word, then click a struck line to put the passage back on the timeline. A second click cuts it again."]),
      ("Coupes", "Cuts"))

d.add(title(("Lecture", "Playback"), ("Corriger à la main", "Fixing by hand")) +
      table((["Touche", "Action"], ["Key", "Action"]),
            [(["Espace", "Lecture ou pause"], ["Space", "Play or pause"]),
             (["S", "Activer ou couper le saut des coupes"], ["S", "Turn Skip cuts on or off"]),
             (["K", "Garder le passage coupé sous la tête de lecture"], ["K", "Keep the cut passage under the playhead"]),
             (["X", "Couper une seconde autour de la tête de lecture"], ["X", "Cut one second around the playhead"]),
             (["← →", "Image précédente ou suivante"], ["← →", "Previous or next frame"]),
             (["⌘Z", "Annuler une coupe ou une restauration"], ["⌘Z", "Undo a cut or a restore"]),
             (["⌘/", "Afficher les raccourcis"], ["⌘/", "Show the shortcuts"])]) +
      text(["Un clic sur une zone colorée de la timeline la restaure ou la recoupe. Le curseur Zoom agrandit la timeline autour de la tête de lecture."],
           ["Clicking a coloured area of the timeline restores it or cuts it again. The Zoom slider magnifies the timeline around the playhead."]),
      ("Coupes", "Cuts"))

# 3
d.opener("3", ("Multicam et export", "Multicam and export"),
         ("Aligner plusieurs pistes, puis sortir une timeline ou un fichier.", "Line up several tracks, then write a timeline or a file."),
         "export.jpg", ("Export", "Export"))

d.add(title(("Multicam", "Multicam"), ("Synchroniser par le son", "Sync by sound")) +
      shot("multicam", ("Deux caméras et un micro, avant synchronisation.", "Two cameras and a microphone, before syncing.")) +
      text(["Ouvrez au moins deux fichiers, allez dans <b>Multicam</b> et cliquez sur <b>Synchroniser les pistes</b>. Un clic sur une piste en fait la piste maître : ses coupes s'appliquent à toutes. À l'export, seules les portions présentes dans toutes les pistes sont gardées."],
           ["Open at least two files, go to <b>Multicam</b> and click <b>Sync Tracks</b>. Clicking a track makes it the master, and its cuts apply to all of them. On export, only the parts present in every track are kept."]),
      ("Multicam", "Multicam"))

d.add(title(("Export", "Export"), ("Cibles et options", "Targets and options")) +
      shot("export", ("Les options d'export.", "The export options.")) +
      table((["Cible", "Fichier produit"], ["Target", "Output"]),
            [(["FCP, Resolve", "FCPXML 1.11 : une timeline qui renvoie à vos fichiers, avec des marqueurs de coupe si l'option est cochée"], ["FCP, Resolve", "FCPXML 1.11: a timeline pointing to your files, with cut markers if the option is on"]),
             (["Premiere", "XMEML v4 (.xml)"], ["Premiere", "XMEML v4 (.xml)"]),
             (["Vidéo", "H.264, HEVC, ProRes 422 ou WAV ; WAV pour un rush audio"], ["Video", "H.264, HEVC, ProRes 422 or WAV; WAV for an audio clip"])]) +
      text(["Le bouton d'export (ou ⌘E) propose le nom du rush suivi de _mTRIM, dans son dossier. Un export vidéo en cours peut être annulé."],
           ["The export button (or ⌘E) suggests the clip name followed by _mTRIM, in the same folder. A video export can be cancelled while it runs."]),
      ("Export", "Export"))

# 4
d.chapter("4", ("Réglages", "Settings"))
d.add(title(("Réglages", "Settings"), ("Apparence et transcription", "Appearance and transcription")) +
      shot_side("reglages",
                "<p>Ouvrez les réglages avec ⌘, ou la roue dentée.</p><p>Thème clair, sombre ou automatique, police très lisible, taille du texte (100 à 150 %) et taille de l'interface (90 à 150 %, ⌥+, ⌥−, ⌥0).</p>",
                "<p>Open the settings with ⌘, or the gear button.</p><p>Light, dark or automatic theme, highly readable font, text size (100 to 150%) and interface size (90 to 150%, ⌥+, ⌥−, ⌥0).</p>", width="66mm") +
      table((["Moteur", "Ce qu'il demande"], ["Engine", "What it needs"]),
            [(["Apple (par défaut)", "L'autorisation de reconnaissance vocale. En mode Auto, il suit la langue de l'appli."], ["Apple (default)", "Speech recognition permission. On Auto, it follows the app language."]),
             (["Whisper", "whisper-cli et un modèle GGML. L'onglet Transcription peut installer l'un avec Homebrew et télécharger l'autre (547 Mo)."], ["Whisper", "whisper-cli and a GGML model. The Transcription tab can install the former with Homebrew and download the latter (547 MB)."])]) +
      note(("La transcription et le montage se font sur le Mac. Le réseau sert aux mises à jour et, si vous le demandez, à installer Whisper.",
            "Transcription and editing happen on the Mac. The network is used for updates and, if you ask, to install Whisper.")) +
      identity("mTRIM, DESKTOP MAC TOOLKIT", "mTRIM, DESKTOP MAC TOOLKIT"),
      ("Réglages", "Settings"))
