# VBT

App per iPhone con LiDAR: misura la distanza del disco e registra la serie.

A fine serie mostra velocità media concentrica (MCV) e ROM di ogni ripetizione, e la perdita di velocità dalla ripetizione più veloce all'ultima.

## Uso
1. Metti l'iPhone in verticale sul treppiede.
2. Tocca il centro del disco. Il cerchio giallo deve coincidere con il bordo di un disco da 450 mm.
3. Scegli Panca, Stacco o Squat.
4. Con il bilanciere fermo, premi Registra. Tieni il bilanciere fermo per 3 secondi: il tocco sullo schermo fa vibrare il telefono, e l'app misura il raggio del disco.
5. A fine serie premi Stop e leggi i risultati.

Ogni serie crea una cartella in File › Sul mio iPhone › VBT:
- `video.mov`: HEVC, con i tempi reali dei fotogrammi;
- `fotogrammi.csv`: tempo, parametri ottici, distanza del disco e inclinazione del telefono per ogni fotogramma;
- `traccia.csv`: posizione, altezza e raggio del disco;
- `lidar.csv`: mappa LiDAR a inizio serie, 192 righe di distanze in mm e 192 di confidenze.

Sposta il telefono solo a registrazione ferma. Dopo lo spostamento tocca di nuovo il disco.

## Struttura
- `Core/`: calcoli, senza dipendenze da iOS. Test: `cd Core && swift test`.
- `App/`: fotocamera, registrazione e schermate.
- `project.yml`: progetto Xcode, generato con XcodeGen.
- `.github/workflows/build.yml`: test e IPA senza firma a ogni push su `main`.

Non caricare video o dati di allenamento: `.gitignore` esclude `.mov`, `.mp4` e `.csv`.
