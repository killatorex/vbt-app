---
name: handover
description: Chiude la chat in modo sicuro, aggiornando STATO.md e caricando tutto su GitHub. Usala quando l'utente scrive /handover, "chiudiamo", "fine chat", "passo a un'altra chat" o chiede di salvare il punto della situazione.
---

# Handover

1. Esegui `git status` e `git fetch origin`. Elenca il lavoro non salvato su GitHub.
2. Se hai modificato `Core/`, esegui i test. Se falliscono, scrivilo in `STATO.md`: non nasconderlo.
3. Riscrivi `STATO.md` con le sezioni esistenti. Massimo 60 righe.
   - Togli il lavoro superato.
   - Distingui verificato e non verificato.
   - Il prossimo passo deve essere uno solo ed eseguibile da chi non ha letto questa chat.
   - Riporta le attività in attesa dell'utente e i processi che finiscono con questa chat.
4. Aggiungi a `DECISIONI.md` le decisioni nuove dell'utente.
   Controlla gli allegati di questa chat: quelli che servono ancora devono essere in `killatorex/vbt-riferimento` (privato). Se uno manca, caricalo o scrivi in `STATO.md` che la chat successiva dovrà richiederlo, e dillo all'utente.
5. Controlla che non ci siano nomi, carichi, massimali o altri dati personali: il repository è pubblico.
6. Fai commit e push su `main`. Se cambi solo documenti, la compilazione non parte.
   Se il codice non è pronto per `main`, caricalo su un ramo e scrivi il nome del ramo in `STATO.md`.
7. Verifica il caricamento: `git fetch origin && git status -sb` non deve mostrare commit in attesa.
8. Rispondi all'utente in massimo 5 righe: fatto, prossimo passo, attività a suo carico, "puoi chiudere la chat". Non dire "puoi chiudere" se il push è fallito.
