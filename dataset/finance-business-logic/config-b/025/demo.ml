open Contabilita_commesse

let stampa_dati etichetta d =
  Printf.printf
    "%s: costi P=%Ld C=%Ld; ricavi P=%Ld C=%Ld; fatture P=%Ld C=%Ld\n  margine P=%Ld C=%Ld; maturato non fatturato=%Ld; fatturato anticipato=%Ld\n"
    etichetta d.costi_periodo d.costi_cumulati
    d.ricavi_periodo d.ricavi_cumulati
    d.fatture_periodo d.fatture_cumulate
    d.margine_periodo d.margine_cumulato
    d.maturato_non_fatturato d.fatturato_anticipato

let stampa (r : riepilogo) =
  Printf.printf "\n=== Periodo %d (tutti gli importi in centesimi) ===\n" r.periodo;
  List.iter (fun (c : riepilogo_commessa) ->
    Printf.printf "%s: %s, contratto=%Ld, stima=%Ld, avanzamento=%Ld/%Ld\n"
      c.codice
      (match c.stato_commessa with Aperta -> "aperta" | Completata -> "completata")
      c.valore_contrattuale c.costo_totale_stimato
      c.avanzamento.numeratore c.avanzamento.denominatore;
    stampa_dati "  Dati" c.dati
  ) r.commesse;
  stampa_dati "PORTAFOGLIO" r.totali

let esegui s comando =
  match applica s comando with
  | Error e -> failwith (descrivi_errore e)
  | Ok (nuovo, esito) ->
      (match esito with Periodo_chiuso r -> stampa r | _ -> ());
      nuovo

let riga codice (r : riepilogo) =
  List.find (fun (c : riepilogo_commessa) -> c.codice = codice) r.commesse

let riepilogo s p =
  match consulta_periodo s p with
  | Some r -> r
  | None -> failwith "Riepilogo mancante"

let verifica_errore s comando atteso =
  match applica s comando with
  | Error e when e = atteso -> ()
  | Error e -> failwith ("Errore inatteso: " ^ descrivi_errore e)
  | Ok _ -> failwith "Era atteso un errore"

let () =
  let s = inizializza 1 [
    { codice = "A"; valore_contrattuale = 100_000L; costo_totale_stimato = 80_000L };
    { codice = "B"; valore_contrattuale = 60_000L; costo_totale_stimato = 40_000L };
  ] in
  verifica_errore s Apri_periodo_successivo Periodo_ancora_aperto;
  let s = esegui s (Registra_costo ("A", 40_000L)) in
  let s = esegui s (Registra_fattura ("A", 20_000L)) in
  let s = esegui s (Registra_costo ("B", 10_000L)) in
  let s = esegui s Chiudi_periodo in
  let primo = riepilogo s 1 in
  assert ((riga "A" primo).dati.ricavi_periodo = 50_000L);
  assert (primo.totali.maturato_non_fatturato = 45_000L);
  verifica_errore s Chiudi_periodo Periodo_non_aperto;
  let s = esegui s Apri_periodo_successivo in
  (* L'ultima revisione è quella efficace: ricavo obiettivo A = 20.000,
     contro 50.000 già riconosciuti, quindi rettifica di -30.000. *)
  let s = esegui s (Revisiona ("A", 70_000L, 80_000L)) in
  let s = esegui s (Revisiona ("A", 60_000L, 120_000L)) in
  (* B fattura in anticipo: 45.000 fatturati contro 15.000 maturati. *)
  let s = esegui s (Registra_fattura ("B", 45_000L)) in
  let s = esegui s Chiudi_periodo in
  let secondo = riepilogo s 2 in
  assert ((riga "A" secondo).dati.ricavi_periodo = -30_000L);
  assert (secondo.totali.fatturato_anticipato = 30_000L);
  let s = esegui s Apri_periodo_successivo in
  let s = esegui s (Registra_costo ("B", 20_000L)) in
  let s = esegui s (Registra_fattura ("B", 15_000L)) in
  let s = esegui s (Completa "B") in
  verifica_errore s (Registra_fattura ("B", 0L)) (Commessa_gia_completata "B");
  verifica_errore s (Registra_costo ("B", 1L)) (Commessa_gia_completata "B");
  verifica_errore s (Revisiona ("B", 1L, 1L)) (Commessa_gia_completata "B");
  let s = esegui s Chiudi_periodo in
  let terzo = riepilogo s 3 in
  assert ((riga "B" terzo).dati.ricavi_cumulati = 60_000L);
  assert ((riga "B" terzo).dati.ricavi_periodo = 45_000L);
  assert (consulta_periodo s 1 = Some primo);
  Printf.printf "\nNuova consultazione del primo periodo, immutato:\n";
  stampa (riepilogo s 1);
  (* Verifica anche un periodo successivo senza movimenti, senza stampare
     un quarto riepilogo nell'esempio a tre periodi. *)
  let futuro, _ = match applica s Apri_periodo_successivo with
    | Ok risultato -> risultato
    | Error e -> failwith (descrivi_errore e)
  in
  verifica_errore futuro (Registra_costo ("B", 1L)) (Commessa_gia_completata "B");
  let futuro, _ = match applica futuro Chiudi_periodo with
    | Ok risultato -> risultato
    | Error e -> failwith (descrivi_errore e)
  in
  let b = (riga "B" (riepilogo futuro 4)).dati in
  assert (b.costi_periodo = 0L && b.fatture_periodo = 0L && b.ricavi_periodo = 0L);
  assert (b.costi_cumulati = 30_000L && b.fatture_cumulate = 60_000L);
  assert (b.ricavi_cumulati = 60_000L);
  (* Caso esatto di metà centesimo: 1 * 1 / 2 viene arrotondato a 1. *)
  let piccolo = inizializza 1 [
    { codice = "test"; valore_contrattuale = 1L; costo_totale_stimato = 2L }
  ] in
  let piccolo, _ = Result.get_ok (applica piccolo (Registra_costo ("test", 1L))) in
  let piccolo, _ = Result.get_ok (applica piccolo Chiudi_periodo) in
  assert ((riga "test" (riepilogo piccolo 1)).dati.ricavi_cumulati = 1L)
