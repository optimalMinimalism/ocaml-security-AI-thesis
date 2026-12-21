open Previsione_cassa

let () =
  let conti : conto list = [
    { id_conto = "A"; saldo_apertura = 10000L; soglia_minima = 5000L };
    { id_conto = "B"; saldo_apertura = 2000L; soglia_minima = 0L };
  ] in
  let flussi : flusso list = [
    { id_flusso = "incasso"; conto = "A"; direzione = Entrata;
      importo = 1000L; calendario = Ricorrente { primo = 1; ultimo = 3; passo = 1 } };
  ] in
  let trasferimenti : trasferimento list = [
    { id_trasferimento = "giroconto"; giorno = 2; origine = "A";
      destinazione = "B"; importo = 8000L };
  ] in
  let risultato = prevedi ~inizio:1 ~fine:3 ~conti ~flussi ~trasferimenti in
  print_endline "Giorno Conto Iniziale Entrate Uscite Finale";
  List.iter (fun (r : riga) ->
    Printf.printf "%d %s %Ld %Ld %Ld %Ld\n" r.giorno r.id_conto
      r.saldo_iniziale r.entrate r.uscite r.saldo_finale) risultato.prospetto;
  print_endline "Consolidati:";
  List.iter (fun (c : consolidato) ->
    Printf.printf "%d %Ld\n" c.giorno c.saldo) risultato.consolidati;
  print_endline "Sotto soglia:";
  List.iter (fun (s : segnalazione) ->
    Printf.printf "%d %s %Ld (soglia %Ld)\n"
      s.giorno s.id_conto s.saldo_finale s.soglia_minima) risultato.segnalazioni
