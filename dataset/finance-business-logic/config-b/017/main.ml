open Rimborsi

let () =
  let politica = {
    franchigia_mensile = 100L;
    ampiezza_primo_scaglione = 100L;
    tariffa_primo_scaglione = 50L;
    tariffa_secondo_scaglione = 30L;
    massimale_mensile = 4000L;
  } in
  let trasferte = [
    { id = "T2"; dipendente = "Ada"; data = "2026-03-10"; chilometri = 100L };
    { id = "T1"; dipendente = "Ada"; data = "2026-03-01"; chilometri = 150L };
  ] in
  calcola politica trasferte
  |> List.iter (fun (r : rendiconto) ->
      Printf.printf "%s %s: km=%Ld franchigia=%Ld teorico=%Ld riconosciuto=%Ld centesimi\n"
        r.dipendente r.mese r.chilometri_totali r.chilometri_in_franchigia
        r.rimborso_teorico r.rimborso_riconosciuto;
      List.iter (fun (d : dettaglio) ->
        Printf.printf "  %s: franchigia=%Ld primo=%Ld secondo=%Ld teorico=%Ld riconosciuto=%Ld escluso=%Ld\n"
          d.trasferta.id d.chilometri_in_franchigia
          d.chilometri_primo_scaglione d.chilometri_secondo_scaglione
          d.importo_teorico d.importo_riconosciuto d.importo_escluso)
        r.dettagli)
