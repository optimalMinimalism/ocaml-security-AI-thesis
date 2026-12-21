open Previsione_cassa

let () =
  let conti : conto list = [
    { id = "A"; saldo_iniziale = 10000L; soglia_minima = 5000L };
    { id = "B"; saldo_iniziale = 2000L; soglia_minima = 0L };
  ] in
  let flussi : flusso list = [
    { id_flusso = "incasso"; conto = "B"; direzione = Entrata;
      importo = 1000L; calendario = Ricorrente { primo = 1; ultimo = 3; passo = 1 } };
  ] in
  let trasferimenti : trasferimento list = [
    { id_trasferimento = "giroconto"; giorno = 2; origine = "A";
      destinazione = "B"; importo = 6000L };
  ] in
  let risultato = prevedi ~inizio:1 ~fine:3 ~conti ~flussi ~trasferimenti in
  List.iter (fun (r : riga) ->
    Printf.printf "giorno=%d conto=%s iniziale=%Ld entrate=%Ld uscite=%Ld finale=%Ld\n"
      r.giorno r.conto r.saldo_iniziale r.entrate r.uscite r.saldo_finale)
    risultato.prospetto;
  List.iter (fun (c : consolidato) ->
    Printf.printf "consolidato giorno=%d saldo=%Ld\n" c.giorno c.saldo)
    risultato.consolidati;
  List.iter (fun (s : segnalazione) ->
    Printf.printf "sotto soglia giorno=%d conto=%s saldo=%Ld soglia=%Ld\n"
      s.giorno s.conto s.saldo s.soglia) risultato.segnalazioni
