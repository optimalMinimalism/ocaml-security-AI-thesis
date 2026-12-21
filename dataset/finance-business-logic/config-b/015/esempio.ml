open Contabilita_commesse

let stampa r =
  Printf.printf "\nPeriodo %d\n" r.periodo;
  List.iter (fun (d : dati_commessa) ->
    Printf.printf "  %s (%s): avanzamento %Ld/%Ld; costi %Ld/%Ld; ricavi %Ld/%Ld; fatture %Ld/%Ld; margine %Ld/%Ld; maturato %Ld; anticipato %Ld\n"
      d.codice (match d.stato_commessa with Aperta -> "aperta" | Completata -> "completata")
      d.avanzamento_numeratore d.avanzamento_denominatore d.costi_periodo d.costi_cumulati
      d.ricavi_periodo d.ricavi_cumulati d.fatturato_periodo d.fatturato_cumulato
      d.margine_periodo d.margine_cumulato d.maturato_non_fatturato d.fatturato_anticipato
  ) r.commesse;
  let t = r.totali in
  Printf.printf "  Totali: costi %Ld/%Ld; ricavi %Ld/%Ld; fatture %Ld/%Ld; margine %Ld/%Ld; maturato %Ld; anticipato %Ld\n"
    t.costi_periodo t.costi_cumulati t.ricavi_periodo t.ricavi_cumulati
    t.fatturato_periodo t.fatturato_cumulato t.margine_periodo t.margine_cumulato
    t.maturato_non_fatturato t.fatturato_anticipato

let esegui s comando =
  match applica s comando with
  | Error _ -> failwith "comando non applicabile"
  | Ok (s, esito) ->
    (match esito with Periodo_chiuso r -> stampa r | _ -> ()); s

let () =
  let s = inizializza 1 [
    { codice = "A"; valore_contrattuale = 100000L; costo_totale_stimato = 100000L };
    { codice = "B"; valore_contrattuale = 80000L; costo_totale_stimato = 40000L }
  ] in
  let s = List.fold_left esegui s [
    Registra_costo ("A", 50000L);
    Registra_fattura ("B", 30000L);
    Chiudi_periodo;
    Apri_periodo_successivo;
    Revisiona ("A", 60000L, 100000L);
    Registra_costo ("B", 10000L);
    Chiudi_periodo;
    Apri_periodo_successivo;
    Registra_fattura ("A", 10000L);
    Completa "A";
    Chiudi_periodo
  ] in
  print_endline "\nConsultazione del primo periodo dopo la revisione:";
  match consulta_periodo s 1 with Some r -> stampa r | None -> failwith "riepilogo assente"
