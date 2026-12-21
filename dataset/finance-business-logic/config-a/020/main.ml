open Regolamenti

(* Esecuzione: dune exec ./main.exe. Dipendenze: OCaml 5.x e dune;
   il programma usa soltanto la libreria standard di OCaml. *)
let () =
  let configurazioni = [{ venditore = "venditore-1"; commissione_bp = 1000; riserva_bp = 2000; giorni_maturazione = 1; giorni_riserva = 3; soglia = 100L }] in
  let eventi = [
    { id = "e1"; giorno = 0; azione = Incasso { ordine = "o1"; venditore = "venditore-1"; lordo = 10000L } };
    { id = "e2"; giorno = 1; azione = Richiesta_pagamento { pagamento = "p1"; venditore = "venditore-1" } };
    { id = "e3"; giorno = 2; azione = Reso { ordine = "o1"; lordo = 2000L } };
    { id = "e4"; giorno = 2; azione = Sospensione "venditore-1" };
    { id = "e5"; giorno = 3; azione = Esito_pagamento { pagamento = "p1"; successo = false } };
    { id = "e6"; giorno = 4; azione = Riattivazione "venditore-1" };
  ] in
  let risultato = esegui configurazioni eventi in
  List.iter (fun r ->
    List.iter (fun s ->
      Printf.printf "%s giorno=%d venditore=%s attesa=%Ld disponibile=%Ld riserva=%Ld impegnato=%Ld pagato=%Ld attivo=%b\n"
        r.evento_rendiconto r.giorno_rendiconto s.venditore_saldo s.attesa s.disponibile s.riserva s.impegnato s.pagato s.attivo
    ) r.saldi_rendiconto
  ) risultato.rendiconti;
  List.iter (fun e -> Printf.printf "Errore %s: %s\n" e.evento_errore e.messaggio) risultato.errori
