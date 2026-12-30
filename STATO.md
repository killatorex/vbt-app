# Stato del progetto

Aggiornato: 30/12/2026. Massimo 60 righe: riscrivi, non accumulare.

## Obiettivo
App unica per iPhone 16 Pro. A fine serie mostra velocità media (MCV) per ripetizione, ROM e perdita di velocità. Il LiDAR dà la scala.

## Dove siamo
Fase 2 di 3: l'app calcola MCV, ROM e perdita di velocità per panca, stacco e squat. Prima prova in palestra il 30/12: panca riuscita. Mancano stacco e squat.

| Parte | Stato |
|---|---|
| Distanza dal LiDAR | Verificata in parte. Su parete: 2,041 m a 2,00 m (+2,05%, fuori da ±1%); 2,998 m a 3,00 m (−0,07%). Una lettura per distanza, causa ignota |
| Registrazione | Riuscita su iPhone il 29/12: 3743 fotogrammi, circa 62,5 s, 59,9 fps. Persi 5 dalla fotocamera (0,13%), tutti isolati (intervallo massimo 33,3 ms), 0 nel salvataggio. Una sola prova. Con `build-9`: 319 fotogrammi, 0 persi |
| Compilazione su GitHub | `build-9` pubblicata il 29/12: velocità per le tre alzate e blocco delle misure non plausibili. `build-4` e `build-5` mai pubblicate: nessun Mac libero |
| Test dei calcoli | 31 su 31 superati (30/12) |
| Installazione sull'iPhone | `build-9` installata con iloader da PC Windows il 29/12 sera. Firma valida 7 giorni, fino a circa il 5/1/2027 |
| Calcolo delle velocità | Panca su disco vero (30/12, `build-9`): ripetizioni riconosciute, disco visibile nel 99%, 3952 fotogrammi, 0 persi. Numero di ripetizioni da confermare. Stacco e squat mai provati in palestra |
| Scala su disco vero | Due distanze (30/12): il bordo è più piccolo del cerchio atteso per 450 mm del 2,9% a 2,652 m e del 3,3% a 1,573 m. Diametro apparente 435–437 mm. Incertezza stimata del fit: da ±0,5% a ±1% |

## Prossimo passo
1. Misurare con il metro il diametro del disco usato il 30/12. Se è circa 436 mm la scala è corretta; se è 450 mm il LiDAR legge corto di circa il 3%.
2. Controllare la serie di panca con `fotogrammi.csv`, `traccia.csv` e una schermata del video (circa 165 MB stimati, oltre il limite di 100 MB di GitHub): distanza LiDAR stabile a bilanciere fermo e MCV rifatte in Python. Salvarli in `vbt-riferimento/palestra_3012`, dove sono già le schermate.
3. Provare stacco e squat.

Da proporre all'utente (serve il suo ok): escludere la zona del manicotto dalla misura della distanza. Con il telefono fuori dall'altezza del bilanciere la distanza oscilla, perché a tratti legge il manicotto (riferito dall'utente).

Codice: `EdgeTracker.swift` (bordo del disco) e `RepAnalysis.swift` (ripetizioni). Sui due video di riferimento coincide con la prova in Python entro 0,007 m/s (`vbt-riferimento/prova_bordo` e `confronto_app`). Se il disco è perso la ricerca del bordo si allarga; oltre 0,1 s la ripetizione è non valida.

Se la firma è scaduta, reinstallare con iloader: https://github.com/killatorex/vbt-app/releases/download/build-9/VBT.ipa

## In attesa dell'utente
- Diametro del disco con il metro, ripetizioni eseguite in panca, i due CSV della serie e una schermata dell'inizio del video.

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
- **Scala:** il raggio sul bordo è il 2–3% più piccolo di quello atteso dal LiDAR per 450 mm, sui video vecchi e in palestra. Causa ignota.
- **Perdita di velocità:** l'app confronta prima e ultima ripetizione, non la più veloce. Se la prima non è la più veloce, il valore è più basso.
- **Runner macOS:** quelli di GitHub sono saturi da fine 2026, anche gli Intel. Un job senza passi eseguiti non indica un errore del codice: rilancialo a mano, non in automatico, perché ogni tentativo fallito invia una mail all'utente. La compilazione usa più tipi di Mac in parallelo: guarda se la release esiste, non il colore dell'esecuzione.
- **Link dell'app:** se due compilazioni si sovrappongono, quella vecchia può uscire dopo e prendere il posto della nuova nel link (successo il 29/12: `releases/latest` scarica `build-8`). Le chat non possono modificare le release: dai all'utente il link diretto alla build. Da correggere in `build.yml` con la prossima modifica al codice.
- **SideStore:** richiede LocalDevVPN, tolta dall'App Store a dicembre 2026. Per ora si usa iloader via cavo, da ripetere entro 7 giorni.
- **iloader:** l'errore -29004 è un rifiuto di Apple all'accesso, segnalato dal 20/12/2026 circa. Rimedi riferiti dagli utenti, non ufficiali: "Resetta stato anisette", poi riprovare. Installazione riuscita il 28/12 senza questo errore.

## Dati fuori da questo repository
Script Python di riferimento, misure e video: 3 zip dell'utente (`VBT_parte1_base`, `VBT_parte2_video_panca`, `VBT_parte3_video_stacco`). Non caricarli qui.

- Sono in `killatorex/vbt-riferimento` (privato), caricati e verificati il 29/12. Collegalo con `add_repo`. Non chiedere più i file all'utente.
- `verifica.py` ripete i calcoli correttamente (24/12 e 29/12, Linux).
- In `requirements.txt` la versione di OpenCV è errata: installa `opencv-contrib-python-headless==5.1.0.95`. Il file non è ancora corretto.
