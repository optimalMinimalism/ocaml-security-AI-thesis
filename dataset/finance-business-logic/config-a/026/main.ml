open Ammortamenti

let mese anno numero : mese = { anno; numero }

let euro centesimi =
  Printf.sprintf "%Ld,%02Ld"
    (Int64.div centesimi 100L) (Int64.rem centesimi 100L)

let cespiti : cespite list = [
  {
    identificativo = "A";
    costo = 10001L;
    valore_residuo = 1000L;
    mese_iniziale = mese 2025 11;
    durata_mesi = 3;
    mesi_inattivi = [mese 2025 12];
    dismissione = None;
  };
  {
    identificativo = "B";
    costo = 12000L;
    valore_residuo = 0L;
    mese_iniziale = mese 2025 12;
    durata_mesi = 12;
    mesi_inattivi = [];
    dismissione = Some (mese 2026 2);
  };
]

let () =
  match calcola cespiti with
  | Error errore ->
      let messaggio =
        match errore with
        | Dati_non_validi s -> s
        | Overflow_importi -> "Totale non rappresentabile con int64"
        | Limite_calendario -> "Anno successivo non rappresentabile"
      in
      prerr_endline messaggio;
      exit 1
  | Ok risultato ->
      List.iter
        (fun (r : riga_mensile) ->
          Printf.printf "%04d-%02d %s quota=%s cumulato=%s valore=%s EUR\n"
            r.mese.anno r.mese.numero r.identificativo
            (euro r.quota) (euro r.ammortamento_cumulato)
            (euro r.valore_contabile))
        risultato.dettaglio_mensile;
      List.iter
        (fun (p : piano) ->
          match p.valore_alla_dismissione with
          | None -> ()
          | Some valore ->
              Printf.printf "%s: valore alla dismissione=%s EUR\n"
                p.cespite.identificativo (euro valore))
        risultato.piani;
      List.iter
        (fun (r : riepilogo_annuale) ->
          Printf.printf "%d: ammortamento=%s valore fine anno=%s EUR\n"
            r.anno (euro r.ammortamento_totale)
            (euro r.valore_contabile_totale))
        risultato.riepiloghi
