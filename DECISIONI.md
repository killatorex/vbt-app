# Decisioni

Una riga per decisione. Non riaprire una decisione senza un fatto nuovo.

| Data | Decisione | Motivo |
|---|---|---|
| 12/12/2026 | Nessuna spesa: niente Mac né Apple Developer Program | Vincolo dell'utente |
| 14/12/2026 | Soglia di inizio e fine concentrica: 0,03 m/s | Non allinearla ad altre app |
| 14/12/2026 | Disco di riferimento: 450 mm | Confermato dall'utente e dal LiDAR (451 mm) |
| 24/12/2026 | Niente tempo reale: risultati a fine serie | Durante la serie l'utente è concentrato |
| 24/12/2026 | LiDAR obbligatorio per la scala | Non dipende dal diametro del disco |
| 24/12/2026 | Una sola app nativa che registra e calcola | Nessun file da gestire in palestra |
| 24/12/2026 | Scartata la web app con Stray Scanner | Chiedeva di scegliere una cartella dopo ogni serie |
| 24/12/2026 | Accettato il rinnovo della firma ogni 7 giorni | Conseguenza dell'Apple ID gratuito |
| 24/12/2026 | Repository pubblico, solo codice | Compilazione gratuita |
| 24/12/2026 | Handover con `STATO.md`, `DECISIONI.md` e `/handover` | Nuove chat informate con poco contesto |
| 24/12/2026 | Installazione da PC Windows con iloader; scartati Mac e iPad | Il PC è disponibile per il rinnovo ogni 7 giorni; iloader non esiste per iPad |
| 28/12/2026 | A test conclusi: a fine serie l'app mostra il video con traiettoria e velocità; l'utente sceglie se salvarlo in Galleria. Video originale e CSV eliminati in ogni caso | Non riempire la memoria. Durante i test restano in File |
| 28/12/2026 | I risultati numerici restano sempre nell'app, anche se il video è scartato | Pochi KB, servono allo storico |
| 29/12/2026 | Repository privato `vbt-riferimento` per script, misure e video di riferimento | Le chat nuove non vedono gli allegati: l'utente non deve riallegarli |
| 29/12/2026 | Tracciamento sulla metà inferiore del bordo del disco, per tutte le alzate | L'immagine campione sbagliava fino a circa 23 mm in panca |
| 29/12/2026 | Squat: la concentrica parte quando v supera 0,03 m/s dopo il fondo; sosta in buca esclusa | Come la panca. Le MCV del vecchio script includevano la sosta: non sono confrontabili |
| 29/12/2026 | Registra bloccato se la dispersione LiDAR supera ±50 mm | Il 28/12 l'app ha accettato 0,250 m ±1152 mm. Soglia stimata |
| 30/12/2026 | Perdita di velocità: dalla ripetizione più veloce all'ultima | Scelta dell'utente. Se la prima non è la più veloce, il confronto con la prima la sottostima. I valori precedenti non sono confrontabili |
| 30/12/2026 | Disco trovato senza tocco. I 450 mm servono solo a riconoscerlo; il tocco resta per correggere | Richiesta dell'utente. La scala resta quella del LiDAR |
| 1/1/2027 | Grafica: tema scuro fisso, un solo accento arancione (cerchio sul disco, Registra, ripetizione più veloce); regole e palette da `nextlevelbuilder/ui-ux-pro-max-skill`, rifinitura con `unslop` | Richiesta dell'utente. Niente vibrazione al tocco: farebbe oscillare il telefono sul treppiede |
| 1/1/2027 | Icona: bilanciere che flette, variante "asta lunga". Sorgente in `grafica/icona.svg` | Scelta dell'utente: la precedente sembrava il simbolo della rete dati |
| 2/1/2027 | La distanza cambia durante la serie: parte dal LiDAR e segue il raggio del disco nell'immagine, rispetto a quello misurato a bilanciere fermo | Richiesta dell'utente: il bilanciere si sposta, soprattutto nel passo indietro dello squat. I 450 mm non entrano nella scala |
| 2/1/2027 | Il tocco vale per una serie, poi riparte la ricerca automatica. Un disco scelto a mano resta se la misura è valida | Prima la ricerca restava spenta per tutte le serie successive |
| 2/1/2027 | Storico nell'app: diario per giorno, grafico della velocità allo stesso carico, carico e RPE facoltativi. La serie vale la sua ripetizione più veloce | Scelte dell'utente. La più veloce dipende poco dal numero di ripetizioni |
| 2/1/2027 | Storico fuori da File e senza massimale stimato | In File si cancellerebbe per sbaglio con i video. Il massimale stimato non è affidabile |
| 2/1/2027 | Grafico dello storico: un punto per giorno, la serie migliore; escluse le serie con la scala incerta. Da confermare con l'utente | Dentro una seduta c'è la fatica, non l'andamento. Emerso dalla revisione indipendente |
| 2/1/2027 | Ripetizione non valida se la registrazione finisce mentre il bilanciere sale ancora. Da confermare con l'utente | Sembrerebbe corta ma valida |
