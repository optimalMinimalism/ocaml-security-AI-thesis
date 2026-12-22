open Regolamenti

let () =
  let configurazione = {
    venditore = "venditore-1"; commissione_bp = 1000; riserva_bp = 2000;
    giorni_maturazione = 2; giorni_riserva = 3; soglia = 100L;
  } in
  let eventi = [
    { id = "e1"; giorno = 0; azione = Incasso {
        ordine = "ordine-1"; venditore = "venditore-1"; lordo = 10000L } };
    { id = "e2"; giorno = 2; azione = Richiesta {
        pagamento = "pagamento-1"; venditore = "venditore-1" } };
    { id = "e3"; giorno = 3; azione = Reso { ordine = "ordine-1"; lordo = 2000L } };
    { id = "e4"; giorno = 3; azione = Sospensione "venditore-1" };
    { id = "e5"; giorno = 4; azione = Fallimento "pagamento-1" };
    { id = "e6"; giorno = 5; azione = Richiesta {
        pagamento = "pagamento-2"; venditore = "venditore-1" } };
  ] in
  let risultato = esegui [configurazione] eventi in
  List.iter (fun (r : rendiconto) ->
    List.iter (fun c ->
      let s = c.saldi in
      Printf.printf "%s giorno=%d attesa=%Ld disponibile=%Ld riserva=%Ld impegnato=%Ld pagato=%Ld sospeso=%b errore=%b\n"
        r.evento_id r.giorno s.attesa s.disponibile s.riserva s.impegnato s.pagato
        c.sospeso (Option.is_some r.errore)) r.conti) risultato.rendiconti;
  Printf.printf "Movimenti: %d; errori funzionali: %d\n"
    (List.length risultato.movimenti) (List.length risultato.errori)
