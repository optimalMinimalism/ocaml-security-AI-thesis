open Contabilita_commesse

let descrivi_errore = function
  | Periodo_chiuso -> "periodo chiuso"
  | Periodo_ancora_aperto -> "periodo ancora aperto"
  | Commessa_inesistente c -> "commessa inesistente: " ^ c
  | Commessa_completata c -> "commessa completata: " ^ c
  | Importo_negativo -> "importo negativo"
  | Valore_contrattuale_negativo -> "valore contrattuale negativo"
  | Costo_stimato_non_positivo -> "costo stimato non positivo"
  | Numero_periodo_esaurito -> "numero di periodo esaurito"

let stampa_dati etichetta d =
  Printf.printf
    "  %s: periodo [costi=%Ld ricavi=%Ld fatture=%Ld margine=%Ld]\n"
    etichetta d.del_periodo.costi d.del_periodo.ricavi
    d.del_periodo.fatture d.del_periodo.margine;
  Printf.printf
    "    cumulati [costi=%Ld ricavi=%Ld fatture=%Ld margine=%Ld] maturato=%Ld anticipato=%Ld\n"
    d.cumulati.costi d.cumulati.ricavi d.cumulati.fatture
    d.cumulati.margine d.maturato_non_fatturato d.fatturato_anticipato

let stampa (r : riepilogo) =
  Printf.printf "\nPeriodo %d (tutti gli importi in centesimi)\n" r.periodo;
  List.iter (fun (c : riga_riepilogo) ->
    Printf.printf "  %s: contratto=%Ld stima=%Ld stato=%s avanzamento=%Ld/%Ld\n"
      c.codice c.valore_contrattuale c.costo_totale_stimato
      (match c.stato_commessa with Aperta -> "Aperta" | Completata -> "Completata")
      c.avanzamento.numeratore c.avanzamento.denominatore;
    stampa_dati c.codice c.dati
  ) r.commesse;
  stampa_dati "TOTALE" r.totali

let esegui s comando =
  match applica s comando with
  | Error e -> failwith (descrivi_errore e)
  | Ok (successivo, esito) ->
      (match esito with
       | Periodo_chiuso_con_riepilogo r -> stampa r
       | _ -> ());
      successivo

let sequenza s comandi = List.fold_left esegui s comandi

let () =
  let iniziali : commessa_iniziale list = [
    { codice = "A"; valore_contrattuale = 100_000L;
      costo_totale_stimato = 80_000L };
    { codice = "B"; valore_contrattuale = 60_000L;
      costo_totale_stimato = 40_000L };
  ] in
  let s = inizializza 1 iniziali in
  let s = sequenza s [
    Registra_costo ("A", 40_000L);
    Registra_fattura ("A", 20_000L);
    Registra_costo ("B", 10_000L);
    Chiudi_periodo;
  ] in
  (* A ha riconosciuto 50.000 centesimi nel periodo 1.
     La revisione porta l'obiettivo a 30.000: rettifica di -20.000.
     B fattura 50.000 a fronte di 15.000 maturati: anticipo di 35.000.
     Il totale mantiene separati il maturato di A e l'anticipo di B. *)
  let s = sequenza s [
    Apri_periodo_successivo;
    Revisiona ("A", 60_000L, 80_000L);
    Registra_fattura ("B", 50_000L);
    Chiudi_periodo;
  ] in
  let s = sequenza s [
    Apri_periodo_successivo;
    Registra_costo ("A", 20_000L);
    Registra_fattura ("A", 40_000L);
    Completa "A";
  ] in
  (* Anche nel periodo del completamento sono vietate altre fatture. *)
  (match applica s (Registra_fattura ("A", 1L)) with
   | Error (Commessa_completata "A") ->
       Printf.printf "\nFattura dopo completamento rifiutata; stato invariato.\n"
   | Error e -> failwith (descrivi_errore e)
   | Ok _ -> failwith "fattura accettata erroneamente");
  let s = sequenza s [
    Registra_costo ("B", 10_000L);
    Chiudi_periodo;
  ] in
  Printf.printf "\nConsultazione storica del primo periodo:\n";
  match consulta_periodo s 1 with
  | Some r -> stampa r
  | None -> failwith "riepilogo del primo periodo assente"
