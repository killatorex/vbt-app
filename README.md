# VBT

App per iPhone con LiDAR: misura la distanza del disco e registra la serie.

A fine serie mostra velocità media concentrica (MCV) e ROM di ogni ripetizione, e la perdita di velocità dalla ripetizione più veloce all'ultima.

## Uso
1. Metti l'iPhone in verticale sul treppiede.
2. Inquadra il disco da 450 mm. L'app lo trova da sola e lo indica con il cerchio arancione. Se il cerchio è su un altro disco, o non compare, tocca il centro di quello giusto.
3. Scegli Panca, Stacco o Squat.
4. Con il bilanciere fermo, premi Registra. Tieni il bilanciere fermo per 3 secondi: il tocco sullo schermo fa vibrare il telefono, e l'app misura il raggio del disco.
5. Ora puoi muoverti, anche con un passo indietro dal rack: il cerchio segue il disco. Il disco deve restare nell'inquadratura.
6. A fine serie premi Stop e leggi i risultati.

Nella schermata dei risultati puoi aggiungere carico e RPE. Ogni serie con almeno una ripetizione entra da sola nello Storico: diario per giorno e grafico della velocità allo stesso carico. Lo Storico sta dentro l'app: eliminandola si perde.

Ogni serie crea una cartella in File › Sul mio iPhone › VBT:
- `video.mov`: HEVC, con i tempi reali dei fotogrammi;
- `fotogrammi.csv`: tempo, parametri ottici, distanza del disco e inclinazione del telefono per ogni fotogramma;
- `traccia.csv`: posizione, altezza, raggio e distanza del disco;
- `lidar.csv`: mappa LiDAR a inizio serie, 192 righe di distanze in mm e 192 di confidenze.

Sposta il telefono solo a registrazione ferma. Se hai indicato il disco con un tocco, dopo lo spostamento toccalo di nuovo o premi "Cerca da solo". Dopo ogni serie la ricerca automatica riparte.

## Struttura
- `Core/`: calcoli, senza dipendenze da iOS. Test: `cd Core && swift test`.
- `App/`: fotocamera, registrazione e schermate.
- `project.yml`: progetto Xcode, generato con XcodeGen.
- `.github/workflows/build.yml`: test e IPA senza firma a ogni push su `main`. Avviato a mano su un ramo, fotografa anche le schermate nel simulatore, con dati inventati.

Non caricare video o dati di allenamento: `.gitignore` esclude `.mov`, `.mp4` e `.csv`.
