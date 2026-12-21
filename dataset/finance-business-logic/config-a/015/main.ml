open Contabilita_commesse

let esegui stato comando =
  match applica stato comando with
  | Ok (s, esito) -> (s, esito)
  | Error _ -> failwith "Comando non applicabile"

let stampa (r : riepilogo) =
  Printf.printf "Periodo %d\n" r.periodo;
  List.iter (fun (d : dati_commessa) ->
    Printf.printf "  %s: avanzamento %Ld/%Ld, costi %Ld, ricavi %Ld, fatture %Ld, margine %Ld, margine cumulato %Ld, maturato %Ld, anticipato %Ld\n"
      d.codice d.avanzamento_numeratore d.avanzamento_denominatore d.costi_periodo d.ricavi_periodo d.fatturato_periodo d.margine_periodo d.margine_cumulato d.maturato_non_fatturato d.fatturato_anticipato
  ) r.commesse;
  let t = r.totali in
  Printf.printf "  Totali: costi %Ld, ricavi %Ld, fatture %Ld, margine %Ld, margine cumulato %Ld, maturato %Ld, anticipato %Ld\n"
    t.costi_periodo t.ricavi_periodo t.fatturato_periodo t.margine_periodo t.margine_cumulato t.maturato_non_fatturato t.fatturato_anticipato

let passo s c = fst (esegui s c)
let chiudi s = match esegui s Chiudi_periodo with
  | s, Periodo_chiuso r -> stampa r; s
  | _ -> assert false

let () =
  let s = inizializza 1 [
    { codice = "A"; valore_contrattuale = 100_000L; costo_totale_stimato = 100_000L };
    { codice = "B"; valore_contrattuale = 80_000L; costo_totale_stimato = 40_000L }
  ] in
  let s = passo s (Registra_costo ("A", 50_000L)) in
  let s = passo s (Registra_fattura ("B", 30_000L)) in
  let s = chiudi s in
  let s = passo s Apri_periodo_successivo in
  let s = passo s (Revisiona ("A", 40_000L, 100_000L)) in
  let s = passo s (Registra_costo ("B", 10_000L)) in
  let s = chiudi s in
  let s = passo s Apri_periodo_successivo in
  let s = passo s (Registra_fattura ("A", 20_000L)) in
  let s = passo s (Completa "A") in
  let s = chiudi s in
  Printf.printf "Nuova consultazione del primo periodo:\n";
  match consulta_periodo s 1 with Some r -> stampa r | None -> assert false
