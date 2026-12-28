# Stato del progetto

Aggiornato: 28/12/2026. Massimo 60 righe: riscrivi, non accumulare.

## Obiettivo
App unica per iPhone 16 Pro. A fine serie mostra velocità media (MCV) per ripetizione, ROM e perdita di velocità. Il LiDAR dà la scala.

## Dove siamo
Fase 1 di 3: app minima installata e aperta su iPhone il 28/12 (`build-3`). Le prove a casa sono quasi concluse.

| Parte | Stato |
|---|---|
| Distanza dal LiDAR | Verificata in parte. Su parete: 2,041 m a 2,00 m (+2,05%, fuori da ±1%); 2,998 m a 3,00 m (−0,07%). Una lettura per distanza, causa ignota |
| Registrazione | 60,0 fps. In `build-3` si è interrotta dopo 23,2 s. Correzione in `build-6`: test dei calcoli superati, **non provata su iPhone** |
| Compilazione su GitHub | `build-6` pubblicata il 28/12 (Xcode 26.6). `build-4` e `build-5` mai pubblicate: nessun Mac libero |
| Test dei calcoli | 20 su 20 superati (28/12) |
| Installazione sull'iPhone | Riuscita con iloader da PC Windows. Firma valida 7 giorni, fino a circa il 4/1/2027 (con `build-6` riparte da 7 giorni) |
| Calcolo delle velocità | Non iniziato |

## Prossimo passo
Provare `build-6` su iPhone. L'utente ha già le istruzioni dal 28/12 e non ha ancora risposto. Chiedigli di:
1. Scaricare di nuovo `VBT.ipa` e ripetere "Import IPA" in iloader, senza eliminare prima VBT.
2. Registrare almeno 60 s e mandare la schermata del riepilogo. Attesi circa 3600 fotogrammi; 1 o 2 persi sono accettabili.
3. Se si interrompe ancora, mandare la schermata dell'errore: ora mostra codici e dati.

File: https://github.com/killatorex/vbt-app/releases/latest/download/VBT.ipa

## In attesa dell'utente
- In palestra, a bilanciere fermo: schermata del cerchio giallo sul disco da 450 mm, da due distanze (circa 1 m di differenza). Misura il cerchio in pixel: è la verifica decisiva della scala.
- Risposta alla proposta di iniziare la fase 2 sui video esistenti. Se sì, serve `VBT_parte1_base`.

## Processi rimasti aperti
- Nessuno. La prova su Mac con due fotogrammi scambiati (run 52355070253) è fermata il 28/12: 8 tentativi senza Mac libero, ognuno con una mail di errore all'utente. Non rilanciarla in automatico. La conferma della correzione viene dalla registrazione di almeno 60 s su iPhone. Se si interrompe ancora, il codice della prova è nella cronologia del ramo `claude/intelligent-ride-q0g0wq`.

## Dopo la prova
- **Fase 2:** tracciamento del disco robusto, poi MCV, ROM e perdita di velocità. Prima in confronto con gli script Python di riferimento.
- **Fase 3:** carico e RPE, storico, massimale stimato. Profondità dello squat esclusa: non ancora affidabile.
- **Fine serie, a test conclusi:** video analizzato con scelta di salvataggio in Galleria, poi eliminazione di video originale e CSV (vedi `DECISIONI.md`).
- Da decidere: una sola definizione di inizio concentrica per le tre alzate.

## Trappole note
- **Tempi:** `rgb.mp4` di Stray Scanner non contiene i tempi reali. Usa `odometry.csv`; il video parte un fotogramma dopo. Effetto sulla MCV: fino a circa 1,5%. La nostra app salva i tempi reali.
- **Misura non plausibile accettata:** l'app ha mostrato 0,250 m con dispersione ±1152 mm e permesso di registrare. Da proporre: un limite alla dispersione.
- **Fotogrammi in ritardo:** ARKit a volte consegna un fotogramma dopo quello successivo, senza profondità (visto 1 su 1393). `FrameClock.add` lo scarta e lo conta tra i persi. Causa quasi certa dell'interruzione: scriverlo fa fallire il video.
- **Focale variabile:** `fx` cambia con la messa a fuoco (circa 1336 e 1368 px in due misure del 28/12, +2,4%). Nei calcoli usa `fx` di ogni fotogramma dal CSV, non un valore fisso.
- **Tracciamento panca:** è l'errore maggiore (circa ±4%), più della scala LiDAR (±1%).
- **Runner macOS:** quelli di GitHub sono saturi da fine 2026, anche gli Intel. Un job senza passi eseguiti non indica un errore del codice: rilancialo a mano, non in automatico, perché ogni tentativo fallito invia una mail all'utente. La compilazione usa più tipi di Mac in parallelo: guarda se la release esiste, non il colore dell'esecuzione.
- **SideStore:** richiede LocalDevVPN, tolta dall'App Store a dicembre 2026. Per ora si usa iloader via cavo, da ripetere entro 7 giorni.
- **iloader:** l'errore -29004 è un rifiuto di Apple all'accesso, segnalato dal 20/12/2026 circa. Rimedi riferiti dagli utenti, non ufficiali: "Resetta stato anisette", poi riprovare. Installazione riuscita il 28/12 senza questo errore.

## Dati fuori da questo repository
Script Python di riferimento, misure e riepilogo sono in 3 zip dell'utente: `VBT_parte1_base`, `VBT_parte2_video_panca`, `VBT_parte3_video_stacco`. Chiedili solo se servono. Non caricarli qui.

- `verifica.py` ripete i calcoli correttamente (24/12, Linux).
- In `requirements.txt` la versione di OpenCV è errata: installa `opencv-contrib-python-headless==5.1.0.95`. Il file non è ancora corretto.
- `HANDOVER.md` nello zip precede questa app: per lo stato vale questo file.
