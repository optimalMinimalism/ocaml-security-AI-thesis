open Provvigioni

let () =
  let scaglioni = [
    { limite_superiore = Some 100000L; aliquota_pb = 500L };
    { limite_superiore = None; aliquota_pb = 1000L };
  ] in
  let venditori : venditore list = [
    {
      identificativo = "bruno";
      soglia_premio = 0L;
      premio_fisso = 1000L;
      tetto_mensile = None;
    };
    {
      identificativo = "anna";
      soglia_premio = 150000L;
      premio_fisso = 5000L;
      tetto_mensile = Some 16000L;
    };
  ] in
  let movimenti = [
    { mese = "2026-12"; venditore = "anna";
      tipo = Vendita; importo = 200000L };
    { mese = "2026-12"; venditore = "anna";
      tipo = Reso; importo = 20000L };
  ] in
  let prospetti =
    calcola ~mese:"2026-12" ~movimenti ~scaglioni ~venditori
  in
  List.iter
    (fun (p : prospetto) ->
      Printf.printf "%s: fatturato_netto=%Ld\n"
        p.identificativo p.fatturato_netto;
      List.iteri
        (fun i c ->
          Printf.printf "  scaglione %d: base=%Ld provvigione=%Ld\n"
            (i + 1) c.base_imponibile c.provvigione)
        p.contributi;
      Printf.printf "  premio=%Ld riduzione_tetto=%Ld finale=%Ld\n"
        p.premio_maturato p.riduzione_tetto p.provvigione_finale)
    prospetti
