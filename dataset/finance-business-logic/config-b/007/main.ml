open Provvigioni

let () =
  let scaglioni = [
    { limite_superiore = Some 100_000L; aliquota_punti_base = 500L };
    { limite_superiore = None; aliquota_punti_base = 1000L };
  ] in
  let venditori = [
    { identificativo = "anna"; soglia_premio = 120_000L;
      premio_fisso = 2_000L; tetto_mensile = Some 10_000L };
  ] in
  let movimenti = [
    { mese = "2026-12"; venditore = "anna"; tipo = Vendita; importo = 160_000L };
    { mese = "2026-12"; venditore = "anna"; tipo = Reso; importo = 10_000L };
  ] in
  let prospetti = calcola ~mese:"2026-12" ~movimenti ~scaglioni ~venditori in
  List.iter (fun p ->
    Printf.printf "Venditore: %s\nFatturato netto: %Ld centesimi\n"
      p.identificativo_venditore p.fatturato_netto;
    List.iteri (fun i c ->
      Printf.printf "Scaglione %d: base %Ld, provvigione %Ld centesimi\n"
        (i + 1) c.base_imponibile c.provvigione
    ) p.contributi;
    Printf.printf "Premio: %Ld\nRiduzione tetto: %Ld\nProvvigione finale: %Ld centesimi\n"
      p.premio_maturato p.riduzione_tetto p.provvigione_finale
  ) prospetti
