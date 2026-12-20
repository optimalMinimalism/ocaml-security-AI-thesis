open Provvigioni

let () =
  let scaglioni : scaglione list = [
    { limite_superiore = Some 100000L; aliquota_pb = 500L };
    { limite_superiore = None; aliquota_pb = 1000L };
  ] in
  let venditori : venditore list = [
    { identificativo = "Bruno"; soglia_premio = 0L;
      premio_fisso = 500L; tetto_mensile = None };
    { identificativo = "Anna"; soglia_premio = 150000L;
      premio_fisso = 2000L; tetto_mensile = Some 11000L };
  ] in
  let movimenti : movimento list = [
    { mese = "2026-12"; venditore = "Anna";
      tipo = Vendita; importo = 180000L };
    { mese = "2026-12"; venditore = "Anna";
      tipo = Reso; importo = 30000L };
  ] in
  let prospetti = calcola ~mese:"2026-12" ~movimenti ~scaglioni ~venditori in
  List.iter
    (fun (p : prospetto) ->
      Printf.printf "%s: fatturato netto=%Ld\n"
        p.identificativo p.fatturato_netto;
      List.iteri
        (fun i (c : contributo_scaglione) ->
          Printf.printf "  scaglione %d: base=%Ld, provvigione=%Ld\n"
            (i + 1) c.base_imponibile c.provvigione)
        p.contributi;
      Printf.printf "  premio=%Ld, riduzione tetto=%Ld, finale=%Ld\n"
        p.premio_maturato p.riduzione_tetto p.provvigione_finale)
    prospetti
