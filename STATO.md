# Stato del progetto

Aggiornato: 30/12/2026. Massimo 60 righe: riscrivi, non accumulare.

## Obiettivo
App unica per iPhone 16 Pro. A fine serie mostra velocità media (MCV) per ripetizione, ROM e perdita di velocità. Il LiDAR dà la scala.

## Dove siamo
Fase 2 di 3: l'app calcola MCV, ROM e perdita di velocità per panca, stacco e squat. Manca la prova in palestra, su un disco vero.

| Parte | Stato |
|---|---|
| Distanza dal LiDAR | Verificata in parte. Su parete: 2,041 m a 2,00 m (+2,05%, fuori da ±1%); 2,998 m a 3,00 m (−0,07%). Una lettura per distanza, causa ignota |
| Registrazione | Riuscita su iPhone il 29/12: 3743 fotogrammi, circa 62,5 s, 59,9 fps. Persi 5 dalla fotocamera (0,13%), tutti isolati (intervallo massimo 33,3 ms), 0 nel salvataggio. Una sola prova. Con `build-9`: 319 fotogrammi, 0 persi |
| Compilazione su GitHub | `build-9` pubblicata il 29/12: velocità per le tre alzate e blocco delle misure non plausibili. `build-4` e `build-5` mai pubblicate: nessun Mac libero |
| Test dei calcoli | 31 su 31 superati (30/12) |
| Installazione sull'iPhone | `build-9` installata con iloader da PC Windows il 29/12 sera. Firma valida 7 giorni, fino a circa il 5/1/2027 |
| Calcolo delle velocità | Nell'app per le tre alzate. Prova a casa senza disco (30/12): 319 fotogrammi, 0 persi, nessuna ripetizione, come atteso. Mai provato su un disco vero. Squat: verificato solo con dati simulati |

## Prossimo passo
Attendere le schermate dell'allenamento con `build-9`, già installata. L'utente ha già le istruzioni: non ripeterle, se non le chiede. All'arrivo controllare, in quest'ordine:
1. Cerchio giallo sul bordo del disco: dà la verifica della scala.
2. "Disco visibile" vicino al 100% e numero di ripetizioni corretto.
3. MCV e ROM plausibili. Se qualcosa non torna, chiedere video, `fotogrammi.csv` e `traccia.csv` di quella serie (File › Sul mio iPhone › VBT) e salvarli in `vbt-riferimento`.

Codice: `EdgeTracker.swift` (bordo del disco) e `RepAnalysis.swift` (ripetizioni). Sui due video di riferimento coincide con la prova in Python entro 0,007 m/s (`vbt-riferimento/prova_bordo` e `confronto_app`). **Mai provato su un disco ripreso dall'app.** Se il disco è perso la ricerca del bordo si allarga; oltre 0,1 s la ripetizione è non valida.

Se la firma è scaduta, reinstallare con iloader: https://github.com/killatorex/vbt-app/releases/download/build-9/VBT.ipa

## In attesa dell'utente
- Schermata dei risultati di una serie, con il numero di build in fondo.
- A bilanciere fermo: schermata del cerchio giallo sul disco da 450 mm, da due distanze (circa 1 m di differenza). È la verifica decisiva della scala.

## Processi rimasti aperti
- Nessuno. Il codice della vecchia prova su Mac (due fotogrammi scambiati) è nella cronologia del ramo `claude/intelligent-ride-q0g0wq`: serve solo se una registrazione si interrompe ancora. Non rilanciarla in automatico.

## Dopo la prova
- **Fase 3:** carico e RPE, storico, massimale stimato. Profondità dello squat esclusa: non ancora affidabile.
- **Fine serie, a test conclusi:** video analizzato con scelta di salvataggio in Galleria, poi eliminazione di video originale e CSV (vedi `DECISIONI.md`).

## Trappole note
- **Tempi:** `rgb.mp4` di Stray Scanner non contiene i tempi reali. Usa `odometry.csv`; il video parte un fotogramma dopo. Effetto sulla MCV: fino a circa 1,5%. La nostra app salva i tempi reali.
- **Misura non plausibile:** oltre ±50 mm di dispersione Registra è disattivato (dal 29/12, da `build-9`). Soglia stimata: se blocca dischi validi, rivederla.
- **Fotogrammi in ritardo:** ARKit a volte consegna un fotogramma dopo quello successivo, senza profondità (visto 1 su 1393). `FrameClock.add` lo scarta e lo conta tra i persi dalla fotocamera: il riepilogo non distingue i due casi. Causa quasi certa dell'interruzione di `build-3`: scriverlo fa fallire il video.
- **Focale variabile:** `fx` cambia con la messa a fuoco (circa 1336 e 1368 px in due misure del 28/12, +2,4%). Nei calcoli usa `fx` di ogni fotogramma dal CSV, non un valore fisso.
- **Tracciamento panca:** `track3.py` (immagine campione) sbaglia fino a circa 23 mm. Non usarlo come riferimento. La circonferenza intera non va bene: in alto spunta il disco dietro.
- **Scala in panca:** il raggio misurato sul bordo è il 2% più piccolo di quello atteso dal LiDAR per 450 mm. Causa ignota: la decide la verifica in palestra.
- **Prova del bordo:** metodo corretto sugli stessi due video. Va confermato su video nuovi, squat compreso.
- **Runner macOS:** quelli di GitHub sono saturi da fine 2026, anche gli Intel. Un job senza passi eseguiti non indica un errore del codice: rilancialo a mano, non in automatico, perché ogni tentativo fallito invia una mail all'utente. La compilazione usa più tipi di Mac in parallelo: guarda se la release esiste, non il colore dell'esecuzione.
- **Link dell'app:** se due compilazioni si sovrappongono, quella vecchia può uscire dopo e prendere il posto della nuova nel link (successo il 29/12: `releases/latest` scarica `build-8`). Le chat non possono modificare le release: dai all'utente il link diretto alla build. Da correggere in `build.yml` con la prossima modifica al codice.
- **SideStore:** richiede LocalDevVPN, tolta dall'App Store a dicembre 2026. Per ora si usa iloader via cavo, da ripetere entro 7 giorni.
- **iloader:** l'errore -29004 è un rifiuto di Apple all'accesso, segnalato dal 20/12/2026 circa. Rimedi riferiti dagli utenti, non ufficiali: "Resetta stato anisette", poi riprovare. Installazione riuscita il 28/12 senza questo errore.

## Dati fuori da questo repository
Script Python di riferimento, misure e video: 3 zip dell'utente (`VBT_parte1_base`, `VBT_parte2_video_panca`, `VBT_parte3_video_stacco`). Non caricarli qui.

- Sono in `killatorex/vbt-riferimento` (privato), caricati e verificati il 29/12. Collegalo con `add_repo`. Non chiedere più i file all'utente.
- `verifica.py` ripete i calcoli correttamente (24/12 e 29/12, Linux).
- In `requirements.txt` la versione di OpenCV è errata: installa `opencv-contrib-python-headless==5.1.0.95`. Il file non è ancora corretto.
