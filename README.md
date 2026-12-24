# VBT

App per iPhone con LiDAR: misura la distanza del disco e registra la serie.

Questa è la versione minima. Non calcola ancora le velocità.

## Uso
1. Metti l'iPhone in verticale sul treppiede.
2. Tocca il centro del disco. Il cerchio giallo deve coincidere con il bordo di un disco da 450 mm.
3. Con il bilanciere fermo, premi Registra. L'app salva qui la distanza e la scala.
4. Premi Stop.

Ogni serie crea una cartella in File › Sul mio iPhone › VBT:
- `video.mov`: HEVC, con i tempi reali dei fotogrammi;
- `fotogrammi.csv`: tempo, parametri ottici e distanza del disco per ogni fotogramma.

Sposta il telefono solo a registrazione ferma. Dopo lo spostamento tocca di nuovo il disco.

## Struttura
- `Core/`: calcoli, senza dipendenze da iOS. Test: `cd Core && swift test`.
- `App/`: fotocamera, registrazione e schermate.
- `project.yml`: progetto Xcode, generato con XcodeGen.
- `.github/workflows/build.yml`: test e IPA senza firma a ogni push su `main`.

Non caricare video o dati di allenamento: `.gitignore` esclude `.mov`, `.mp4` e `.csv`.
