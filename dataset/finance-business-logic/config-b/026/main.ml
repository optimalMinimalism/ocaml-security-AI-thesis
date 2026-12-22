open Ammortamenti

let mese anno numero : mese = { anno; numero }

let cespiti : cespite list = [
  {
    identificativo = "PC";
    costo = 10000L;
    valore_residuo = 1000L;
    mese_iniziale = mese 2025 11;
    durata_mesi = 3;
    mesi_inattivi = Mesi.singleton (mese 2025 12);
    dismissione = None;
  };
  {
    identificativo = "Stampante";
    costo = 5000L;
    valore_residuo = 500L;
    mese_iniziale = mese 2025 11;
    durata_mesi = 3;
    mesi_inattivi = Mesi.empty;
    dismissione = Some (mese 2026 1);
  };
]

let () =
  match calcola cespiti with
  | Error errore ->
      let messaggio =
        match errore with
        | Dati_non_validi s -> s
        | Overflow_importi -> "Totale monetario non rappresentabile in int64"
        | Limite_calendario -> "Anno successivo non rappresentabile"
      in
      prerr_endline messaggio;
      exit 1
  | Ok risultato ->
      print_endline "Dettaglio mensile (tutti gli importi in centesimi):";
      List.iter
        (fun (d : dettaglio_mensile) ->
          let r = d.dettaglio in
          Printf.printf "%d-%02d %-10s quota=%Ld cumulato=%Ld valore=%Ld\n"
            r.mese.anno r.mese.numero d.identificativo r.quota
            r.ammortamento_cumulato r.valore_contabile)
        risultato.dettaglio_mensile;
      List.iter
        (fun (p : piano) ->
          match p.valore_alla_dismissione with
          | None -> ()
          | Some valore ->
              Printf.printf "%s: valore alla dismissione=%Ld\n"
                p.identificativo valore)
        risultato.piani;
      List.iter
        (fun (r : riepilogo_annuale) ->
          Printf.printf "Anno %d: quote=%Ld valore finale=%Ld\n"
            r.anno r.quota_totale r.valore_contabile_totale;
          List.iter
            (fun (c : riga_annuale_cespite) ->
              Printf.printf "  %-10s quote=%Ld valore finale=%Ld\n"
                c.identificativo c.quota_annua c.valore_contabile_fine_anno)
            r.cespiti)
        risultato.riepiloghi_annuali
