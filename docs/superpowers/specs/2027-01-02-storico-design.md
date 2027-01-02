# Storico delle alzate

**Scopo.** Rivedere le serie e confrontare la velocità allo stesso carico nel tempo, senza gestire file in palestra.

## Scelte dell'utente (2/1/2027)
- Dati a mano: carico e RPE, facoltativi, modificabili anche dopo.
- Prima schermata: diario per giorno, filtro per alzata, grafico della velocità allo stesso carico.
- Velocità della serie: la ripetizione più veloce.

## Comportamento
1. A ogni Stop la serie entra da sola nello storico, se ha almeno una ripetizione. Anche se il video non si salva.
2. Carico e RPE partono vuoti. L'ultimo carico di quell'alzata è proposto con un pulsante: non si salva mai un carico che l'utente non ha confermato.
3. Le ripetizioni non valide restano visibili, ma non contano nella velocità della serie. Una serie senza ripetizioni valide non entra nel grafico.
4. Il grafico mostra solo serie della stessa alzata e dello stesso carico, da due in su, le ultime 12. Un punto per serie, in ordine di tempo.
5. Eliminazione con conferma, dallo scorrimento e dal dettaglio. Video e CSV in File restano.

## Dati
- Un file JSON con versione, in Application Support: non compare in File, quindi non si cancella per sbaglio liberando spazio.
- Scrittura atomica. Un file illeggibile non viene mai sovrascritto: viene messo da parte. Un file di una versione futura non viene toccato.
- Se il salvataggio fallisce, l'app lo dice e la serie resta in memoria fino alla chiusura.

## Approcci valutati
- **JSON (scelto):** pochi KB, si prova su Linux, nessuna dipendenza.
- SwiftData: si prova solo su Mac, migrazioni più delicate. Inutile per qualche migliaio di righe.
- Rileggere le cartelle delle serie: si perderebbe tutto cancellando i video, contro la decisione del 28/12.

## Fuori dal progetto
Massimale stimato (non affidabile), importazione delle serie vecchie (alzata non salvata, ROM sbagliate), correzione dell'alzata dopo la serie (il calcolo è diverso), esportazione, sincronizzazione.
