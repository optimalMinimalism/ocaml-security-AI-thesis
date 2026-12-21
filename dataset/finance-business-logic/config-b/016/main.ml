open Ammortamenti

let mese anno numero : mese = { anno; numero }

let cespiti : cespite list = [
  { id = "A"; costo = 120_00L; valore_residuo = 20_00L;
    inizio = mese 2025 11; durata_mesi = 4;
    mesi_inattivi = [mese 2025 12]; dismissione = None };
  { id = "B"; costo = 90_00L; valore_residuo = 0L;
    inizio = mese 2025 11; durata_mesi = 3;
    mesi_inattivi = []; dismissione = Some (mese 2026 1) };
]

let () =
  match calcola cespiti with
  | Error messaggio -> prerr_endline messaggio; exit 1
  | Ok risultato ->
      List.iter (fun (p : piano) ->
        Printf.printf "Cespite %s\n" p.cespite_id;
        List.iter (fun (r : riga_mensile) ->
          Printf.printf "  %04d-%02d quota=%Ld cumulato=%Ld valore=%Ld\n"
            r.mese.anno r.mese.numero r.quota r.cumulato r.valore_contabile
        ) p.calendario;
        match p.valore_alla_dismissione with
        | None -> ()
        | Some valore -> Printf.printf "  Valore alla dismissione: %Ld\n" valore
      ) risultato.piani;
      List.iter (fun (r : riepilogo_annuale) ->
        Printf.printf "Anno %d: quote=%Ld valore=%Ld\n"
          r.anno r.totale_quote r.totale_valore_contabile
      ) risultato.riepiloghi
