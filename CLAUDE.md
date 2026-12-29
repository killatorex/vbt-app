# VBT: app iPhone per la velocità del bilanciere

## All'inizio di ogni chat
1. Leggi `STATO.md`. Leggi `DECISIONI.md` solo se devi proporre o cambiare una scelta.
2. Esegui `git fetch origin` e confronta `STATO.md` con gli ultimi commit di `main`.
3. Controlla se un altro ramo è più recente: `git for-each-ref --sort=-committerdate --count=5 refs/remotes/origin`.
4. Se stato e commit non coincidono, fidati dei commit, correggi `STATO.md` e dillo all'utente.
5. Se l'utente scrive solo "continua", riassumi in 3 righe a che punto siamo e proponi il prossimo passo.

## Durante il lavoro
- Aggiorna `STATO.md` a ogni passo concluso, nello stesso commit del codice.
- `STATO.md` si riscrive, non si allunga: massimo 60 righe. La cronologia sta in Git.
- Una decisione dell'utente va in `DECISIONI.md`: una riga, con data e motivo.
- `STATO.md` e `DECISIONI.md` devono arrivare su `main`, altrimenti la chat successiva non li vede. L'utente ha scelto questo metodo. Se il push su `main` è rifiutato, carica un ramo e scrivi il suo nome all'utente.
- Una chat nuova non vede gli allegati delle precedenti. Salva subito i file che l'utente allega e che servono ancora nel repository privato `killatorex/vbt-riferimento`, mai qui. Se ti serve un file, collega prima quel repository con `add_repo`; chiedilo all'utente solo se lì manca.
- Quando l'utente scrive `/handover`, o dice che vuole chiudere, usa la skill `handover`.

## Regole del progetto
1. Proponi e attendi l'ok prima di cambiare metodo di misura, piano o funzioni.
2. Fai una domanda una volta sola, poi aspetta.
3. Nessuna spesa. Niente Mac, niente Apple Developer Program.
4. Il LiDAR per la scala non è derogabile.
5. In palestra l'utente non deve gestire file: registra, preme Stop, legge il risultato.
6. Spiega senza gergo di programmazione. Riduci al minimo i passaggi a carico dell'utente.
7. Il repository è **pubblico**. Non scrivere nomi, dati dell'atleta, carichi, massimali, video o risultati di allenamento.

## Comandi
- Test dei calcoli: `cd Core && swift test`. Senza Swift: `docker run --rm -v "$PWD/Core":/w -w /w swift:6.1 swift test`. Se serve, avvia prima `dockerd`.
- Su Linux l'app non si compila. Lo fa GitHub Actions a ogni push di codice su `main`.
- L'app compilata è in Releases: `VBT.ipa`, senza firma.
