open Ammortamenti

let () =
  let cespiti = [
    { id = "A"; costo = 120_00L; valore_residuo = 20_00L;
      inizio = { anno = 2025; numero = 11 }; durata_mesi = 4;
      inattivi = [{ anno = 2025; numero = 12 }]; dismissione = None };
    { id = "B"; costo = 90_00L; valore_residuo = 0L;
      inizio = { anno = 2025; numero = 11 }; durata_mesi = 3;
      inattivi = []; dismissione = Some { anno = 2026; numero = 1 } }
  ] in
  match calcola cespiti with
  | Error (Input_non_valido messaggio) -> prerr_endline ("Input non valido: " ^ messaggio)
  | Error (Overflow messaggio) -> prerr_endline ("Overflow: " ^ messaggio)
  | Ok risultato ->
      List.iter (fun p ->
        List.iter (fun r ->
          Printf.printf "%s %04d-%02d quota=%Ld cumulato=%Ld valore=%Ld\n"
            p.cespite_id r.mese.anno r.mese.numero r.quota r.cumulato r.valore_contabile
        ) p.calendario;
        Option.iter (fun v -> Printf.printf "%s valore alla dismissione=%Ld\n" p.cespite_id v)
          p.valore_alla_dismissione
      ) risultato.piani;
      List.iter (fun r ->
        Printf.printf "%d quota totale=%Ld valore totale=%Ld\n"
          r.anno r.quota_totale r.valore_contabile_totale
      ) risultato.riepiloghi
