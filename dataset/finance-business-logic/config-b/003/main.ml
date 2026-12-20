open Previsione_cassa

let () =
  let risultato =
    prevedi
      ~intervallo:{ inizio = 1; fine = 3 }
      ~conti:[
        { id_conto = "A"; saldo_apertura = 10000L; soglia_minima = 5000L };
        { id_conto = "B"; saldo_apertura = 2000L; soglia_minima = 0L };
      ]
      ~flussi:[
        { id_flusso = "incasso"; conto = "A"; direzione = Entrata;
          importo = 1000L;
          calendario = Ricorrente { primo = 1; ultimo = 3; passo = 1 } };
      ]
      ~trasferimenti:[
        { id_trasferimento = "giroconto"; giorno = 2;
          origine = "A"; destinazione = "B"; importo = 8000L };
      ]
  in
  Printf.printf "giorno conto iniziale entrate uscite finale (centesimi)\n";
  List.iter
    (fun (r : riga) ->
      Printf.printf "%d %s %Ld %Ld %Ld %Ld\n"
        r.giorno r.conto r.saldo_iniziale r.entrate r.uscite r.saldo_finale)
    risultato.prospetto;
  Printf.printf "Consolidati (centesimi)\n";
  List.iter
    (fun (c : consolidato) -> Printf.printf "%d %Ld\n" c.giorno c.saldo)
    risultato.consolidati;
  Printf.printf "Segnalazioni (centesimi)\n";
  List.iter
    (fun (s : segnalazione) ->
      Printf.printf "%d %s saldo=%Ld soglia=%Ld\n"
        s.giorno s.conto s.saldo_finale s.soglia_minima)
    risultato.segnalazioni
