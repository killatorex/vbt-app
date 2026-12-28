# Stato del progetto

Aggiornato: 28/12/2026. Massimo 60 righe: riscrivi, non accumulare.

## Obiettivo
App unica per iPhone 16 Pro. A fine serie mostra velocità media (MCV) per ripetizione, ROM e perdita di velocità. Il LiDAR dà la scala.

## Dove siamo
Fase 1 di 3: app minima **installata e aperta su iPhone il 28/12**. Distanza verificata solo in parte.

| Parte | Stato |
|---|---|
| Distanza del disco dal LiDAR | Fatta. Provata su 20 fotogrammi reali: scala 3,544–3,556 mm/px, attesa 3,549 |
| Registrazione con tempi reali | Fatta. Anteprima a 60,0 fps su iPhone; interruzione corretta il 28/12, da confermare su iPhone |
| Compilazione su GitHub | Riuscita: l'ultima è `build-3`, stessa app di `build-2` |
| Test dei calcoli | 20 su 20 superati |
| Handover per nuove chat | Attivo, provato una volta |
| Installazione sull'iPhone | Riuscita con iloader il 28/12. Firma valida 7 giorni |
| Calcolo delle velocità | Non iniziato |

## Prossimo passo
Prova a casa. Verifica 1 superata. Verifica 2, su parete: 2,041 m a 2,00 m (+2,05%, fuori da ±1%) e 2,998 m a 3,00 m (−0,07%). Una sola lettura per distanza, causa ignota. Mancano la 3 e la 4:
1. L'app si apre e mostra l'immagine della fotocamera.
2. Tocco su un oggetto largo almeno 40 cm, a 2–3 m: la distanza corrisponde al metro.
3. Il cerchio giallo coincide con il bordo di un disco da 450 mm.
4. Registrazione di 30 s, abilitata solo con una misura valida: annotare fps effettivi e fotogrammi persi dal riepilogo.

File: https://github.com/killatorex/vbt-app/releases/latest/download/VBT.ipa

## In attesa dell'utente
- Verifica 4 da ripetere con `build-5` o successiva: registrare almeno 60 s. Il 28/12 la registrazione si era interrotta dopo 23,2 s.
- In palestra: schermata del cerchio sul disco (verifica 3).

## Dopo la prova
- **Fase 2:** tracciamento del disco robusto, poi MCV, ROM e perdita di velocità. Prima in confronto con gli script Python di riferimento.
- **Fase 3:** carico e RPE, storico, massimale stimato. Profondità dello squat esclusa: non ancora affidabile.
- **Fine serie, a test conclusi:** video analizzato con scelta di salvataggio in Galleria, poi eliminazione di video originale e CSV (vedi `DECISIONI.md`).
- Da decidere: una sola definizione di inizio concentrica per le tre alzate.

## Trappole note
- **Tempi:** `rgb.mp4` di Stray Scanner non contiene i tempi reali. Usa `odometry.csv`; il video parte un fotogramma dopo. Effetto sulla MCV: fino a circa 1,5%. La nostra app salva i tempi reali.
- **Misura non plausibile accettata:** l'app ha mostrato 0,250 m con dispersione ±1152 mm e permesso di registrare. Da proporre: un limite alla dispersione.
- **Fotogrammi in ritardo:** ARKit a volte consegna un fotogramma dopo quello successivo, senza profondità (visto 1 su 1393). `FrameClock.add` lo scarta e lo conta tra i persi. Scriverlo fa fallire il video.
- **Focale variabile:** `fx` cambia con la messa a fuoco (circa 1336 e 1368 px in due misure del 28/12, +2,4%). Nei calcoli usa `fx` di ogni fotogramma dal CSV, non un valore fisso.
- **Tracciamento panca:** è l'errore maggiore (circa ±4%), più della scala LiDAR (±1%).
- **Runner macOS:** quelli arm64 di GitHub sono saturi da dicembre 2026. Usiamo `macos-15-intel`. Un job "cancelled" senza passi eseguiti va solo rilanciato.
- **SideStore:** richiede LocalDevVPN, tolta dall'App Store a dicembre 2026. Per ora si usa iloader via cavo, da ripetere entro 7 giorni.
- **iloader:** l'errore -29004 è un rifiuto di Apple all'accesso, segnalato dal 20/12/2026 circa. Rimedi riferiti dagli utenti, non ufficiali: "Resetta stato anisette", poi riprovare. Installazione riuscita il 28/12 senza questo errore.

## Dati fuori da questo repository
Script Python di riferimento, misure e riepilogo sono in 3 zip dell'utente: `VBT_parte1_base`, `VBT_parte2_video_panca`, `VBT_parte3_video_stacco`. Chiedili solo se servono. Non caricarli qui.

- `verifica.py` ripete i calcoli correttamente (24/12, Linux).
- In `requirements.txt` la versione di OpenCV è errata: installa `opencv-contrib-python-headless==5.1.0.95`. Il file non è ancora corretto.
- `HANDOVER.md` nello zip precede questa app: per lo stato vale questo file.
