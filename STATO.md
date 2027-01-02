# Stato del progetto

Aggiornato: 2/1/2027. Massimo 60 righe: riscrivi, non accumulare.

## Obiettivo
App unica per iPhone 16 Pro. A fine serie mostra velocità media (MCV) per ripetizione, ROM e perdita di velocità. Il LiDAR dà la scala.

## Dove siamo
Fase 2 di 3: l'app calcola MCV, ROM e perdita di velocità per panca, stacco e squat. Prima prova in palestra il 30/12: panca riuscita. Mancano stacco e squat.

| Parte | Stato |
|---|---|
| Distanza dal LiDAR | Verificata in parte. Su parete: 2,041 m a 2,00 m (+2,05%, fuori da ±1%); 2,998 m a 3,00 m (−0,07%). Una lettura per distanza, causa ignota |
| Registrazione | Riuscita su iPhone. Con `build-9`: 3952 fotogrammi in palestra il 30/12, 0 persi. La ricerca automatica gira solo fuori dalla registrazione |
| Compilazione su GitHub | `build-20` pubblicata e verificata il 2/1: bilanciere che si sposta, nuova icona. Da installare, mai provata su iPhone. Installata: `build-19` |
| Disco trovato senza tocco | **Non ha funzionato in palestra** (2/1, `build-19`, stacco). Guasto non riprodotto: sulla schermata dell'utente il codice trova il disco, con LiDAR simulato. Serve `lidar.csv` vero. Corretto: la ricerca restava spenta dopo un tocco |
| Test dei calcoli | 68 su 68 superati (2/1) |
| Installazione sull'iPhone | `build-9` installata con iloader da PC Windows il 29/12 sera. Firma valida 7 giorni, fino a circa il 5/1/2027 |
| Calcolo delle velocità | Panca corretta il 30/12. Stacco il 2/1 con `build-19`: conteggio giusto (4 su 4), alcune ROM sbagliate. Corretto il 2/1: distanza variabile durante la serie, bordo riconosciuto anche da vicino, ripetizione non spezzata da un rallentamento. Provato su due video reali con spostamenti simulati di 20–30 cm: stacco entro il 4%, prima le ripetizioni si perdevano. Panca a 3 m con spostamento: fino all'8%. Mai provato su iPhone; squat senza video reali |
| Scala su disco vero | Problema aperto. Il disco è da 450 mm: confermato di nuovo dall'utente il 30/12, non richiederlo. Il bordo è più piccolo dell'atteso del 2,9% a 2,652 m e del 3,3% a 1,573 m: il LiDAR sembra leggere corto. Causa probabile in parte: la mappa LiDAR è sfumata e il manicotto avvicina la lettura anche sulla faccia (−1,5% con la zona attuale, −0,5% leggendo vicino all'orlo; una sola scena). Confermare con i `lidar.csv` del 2/1 prima di cambiare la lettura |
| Grafica | Rifatta l'1/1 e approvata dall'utente. In `build-19`, che contiene anche tutto `build-15`. Controllata nel simulatore, mai su iPhone. Il cerchio sul disco ora è arancione: verificare che si veda bene. Misure e calcoli invariati. Nuova icona (bilanciere) in `build-20` |

## Prossimo passo
Provare `build-20` in palestra: stacco, e squat con il passo indietro dal rack. Poi analizzare i CSV, compresi quelli del 2/1 (`vbt-riferimento/palestra_0201`): servono per il disco automatico e per la scala. L'utente ha già le istruzioni. Quando arrivano i file, segui la sezione 7 dell'handover completo.

**Handover completo:** `vbt-riferimento/verifiche_3012/HANDOVER_2026-12-30.md` (privato: collegalo con `add_repo`). Contiene risultati, revisioni, limiti e script.
Codice: `DiscFinder.swift` (ricerca senza tocco), `EdgeTracker.swift` (bordo del disco) e `RepAnalysis.swift` (ripetizioni). Sui due video di riferimento coincide con la prova in Python entro 0,007 m/s (`vbt-riferimento/prova_bordo` e `confronto_app`). Dal 30/12: distanza = mediana di 1 s sulla corona 40–85% del raggio (manicotto escluso); raggio cercato entro ±10% e ricontrollato nel primo secondo; altezza corretta per l'inclinazione. Se il disco è perso la ricerca del bordo si allarga; oltre 0,1 s la ripetizione è non valida.
Da installare con iloader, sopra la versione attuale (eliminando l'app si perdono le registrazioni): https://github.com/killatorex/vbt-app/releases/download/build-20/VBT.ipa

## In attesa dell'utente
- Installare `build-20`, poi una serie di stacco e una di squat.
- Per ogni serie: schermata dei risultati, `fotogrammi.csv`, `traccia.csv`, `lidar.csv` e se il cerchio è comparso da solo sul disco giusto.

## Processi rimasti aperti
- Nessuno. Il codice della vecchia prova su Mac (due fotogrammi scambiati) è nella cronologia del ramo `claude/intelligent-ride-q0g0wq`: serve solo se una registrazione si interrompe ancora. Non rilanciarla in automatico.

## Dopo la prova
- **Fase 3:** carico e RPE, storico, massimale stimato. Profondità dello squat esclusa: non ancora affidabile.
- **Fine serie, a test conclusi:** video analizzato con scelta di salvataggio in Galleria, poi eliminazione di video originale e CSV (vedi `DECISIONI.md`).

## Trappole note
- **Skill `ui-ux-pro-max`:** copiata in `.claude/skills` l'1/1/2027 dal repository omonimo di nextlevelbuilder, versione 2.15.0, licenza MIT, senza i test.
- **Schermate di prova:** avvia "Compila app" a mano su un ramo. Le immagini sono blob Git: il codice è negli stati `schermata/...` del commit. Servono circa 20 minuti. Artefatti e log di GitHub non sono scaricabili dalla chat.
- **Tempi:** `rgb.mp4` di Stray Scanner non contiene i tempi reali. Usa `odometry.csv`; il video parte un fotogramma dopo. Effetto sulla MCV: fino a circa 1,5%. La nostra app salva i tempi reali.
- **Misura non plausibile:** oltre ±50 mm di dispersione Registra è disattivato (dal 29/12, da `build-9`). Soglia stimata: se blocca dischi validi, rivederla.
- **Fotogrammi in ritardo:** ARKit a volte consegna un fotogramma dopo quello successivo, senza profondità (visto 1 su 1393). `FrameClock.add` lo scarta e lo conta tra i persi dalla fotocamera: il riepilogo non distingue i due casi. Causa quasi certa dell'interruzione di `build-3`: scriverlo fa fallire il video.
- **Focale variabile:** `fx` cambia con la messa a fuoco (circa 1336 e 1368 px in due misure del 28/12, +2,4%). Nei calcoli usa `fx` di ogni fotogramma dal CSV, non un valore fisso.
- **Tracciamento panca:** `track3.py` (immagine campione) sbaglia fino a circa 23 mm. Non usarlo come riferimento. La circonferenza intera non va bene: in alto spunta il disco dietro.
- **Vibrazione:** il tocco su Registra fa oscillare il telefono sul treppiede: circa ±4 mm a 4,6 Hz, smorzata in 3 s (serie del 30/12). Per questo servono 3 s di attesa.
- **Inclinazione del telefono:** corretta con la gravità di ARKit. Senza correzione l'errore calcolato arriva a circa il 3% a 5° e al 7% a 10°. Verificata solo con geometria simulata.
- **Runner macOS:** quelli di GitHub sono saturi da fine 2026, anche gli Intel. Un job senza passi eseguiti non indica un errore del codice: rilancialo a mano, non in automatico, perché ogni tentativo fallito invia una mail all'utente. La compilazione usa più tipi di Mac in parallelo: guarda se la release esiste, non il colore dell'esecuzione.
- **Link dell'app:** `releases/latest` porta alla build con il numero più alto: corretto in `build.yml` il 30/12 e verificato con `build-12`. Le chat non possono modificare le release.
- **SideStore:** richiede LocalDevVPN, tolta dall'App Store a dicembre 2026. Per ora si usa iloader via cavo, da ripetere entro 7 giorni.
- **iloader:** l'errore -29004 è un rifiuto di Apple all'accesso, segnalato dal 20/12/2026 circa. Rimedi riferiti dagli utenti, non ufficiali: "Resetta stato anisette", poi riprovare. Installazione riuscita il 28/12 senza questo errore.

## Dati fuori da questo repository
- Script Python di riferimento, misure e video (3 zip dell'utente) sono in `killatorex/vbt-riferimento` (privato), caricati e verificati il 29/12. Collegalo con `add_repo`. Non chiedere più i file all'utente.
- `verifica.py` ripete i calcoli correttamente (24/12 e 29/12, Linux).
- In `requirements.txt` la versione di OpenCV è errata: installa `opencv-contrib-python-headless==5.1.0.95`. Il file non è ancora corretto.
