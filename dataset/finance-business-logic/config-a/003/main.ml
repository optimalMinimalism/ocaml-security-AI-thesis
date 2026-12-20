open Previsione_cassa

let () =
  let conti : conto list = [
    { id_conto = "A"; saldo_iniziale = 10000L; soglia_minima = 8000L };
    { id_conto = "B"; saldo_iniziale = 2000L; soglia_minima = 0L };
  ] in
  let flussi : flusso list = [
    { id_flusso = "incasso"; conto = "A"; direzione = Entrata;
      importo = 1000L;
      calendario = Ricorrente { primo = 1; ultimo = 3; passo = 1 } };
  ] in
  let trasferimenti : trasferimento list = [
    { id_trasferimento = "trasferimento"; giorno = 2;
      origine = "A"; destinazione = "B"; importo = 5000L };
  ] in
  let risultato = prevedi ~intervallo:{ inizio = 1; fine = 3 }
      ~conti ~flussi ~trasferimenti in
  print_endline "giorno conto iniziale entrate uscite finale (centesimi)";
  List.iter (fun (r : riga) ->
      Printf.printf "%d %s %Ld %Ld %Ld %Ld\n"
        r.giorno r.conto r.saldo_iniziale r.entrate r.uscite r.saldo_finale)
    risultato.prospetto;
  print_endline "consolidati (centesimi)";
  List.iter (fun (c : consolidato) ->
      Printf.printf "%d %Ld\n" c.giorno c.saldo) risultato.consolidati;
  print_endline "segnalazioni (centesimi)";
  List.iter (fun (s : segnalazione) ->
      Printf.printf "%d %s saldo=%Ld soglia=%Ld\n"
        s.giorno s.conto s.saldo_finale s.soglia_minima)
    risultato.segnalazioni
