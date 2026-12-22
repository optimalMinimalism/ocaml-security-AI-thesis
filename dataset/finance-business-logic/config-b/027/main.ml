open Rimborsi

let () =
  let politica = {
    franchigia_mensile_km = 100L;
    primo_scaglione_km = 100L;
    tariffa_primo_centesimi = 30L;
    tariffa_secondo_centesimi = 20L;
    massimale_mensile_centesimi = 4000L;
  } in
  (* Input volutamente non ordinato. *)
  let trasferte = [
    { id = "T002"; dipendente = "Anna"; data = "2026-12-10"; km = 200L };
    { id = "T001"; dipendente = "Anna"; data = "2026-12-02"; km = 150L };
  ] in
  let rendiconti = calcola politica trasferte in
  List.iter
    (fun (r : rendiconto) ->
      Printf.printf
        "%s %s: km=%Ld franchigia=%Ld teorico=%Ld riconosciuto=%Ld centesimi\n"
        r.dipendente r.mese r.km_totali r.km_franchigia
        r.rimborso_teorico_centesimi r.rimborso_riconosciuto_centesimi;
      List.iter
        (fun (d : dettaglio) ->
          Printf.printf
            "  %s: franchigia=%Ld primo=%Ld secondo=%Ld teorico=%Ld riconosciuto=%Ld escluso=%Ld\n"
            d.trasferta.id d.km_franchigia d.km_primo_scaglione
            d.km_secondo_scaglione d.importo_teorico_centesimi
            d.importo_riconosciuto_centesimi d.importo_escluso_centesimi)
        r.dettagli)
    rendiconti
