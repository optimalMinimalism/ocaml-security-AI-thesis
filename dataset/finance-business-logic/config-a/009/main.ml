open Fatturazione_piani

let () =
  let catalogo = [
    { id_piano = "Base"; prezzo_mensile = 3000L; aliquota_iva = 2200L };
    { id_piano = "Plus"; prezzo_mensile = 6000L; aliquota_iva = 2200L };
  ] in
  let abbonamenti = [{
    id_abbonamento = "cliente-1"; piano_iniziale = Some "Base"; sconto = 0L;
    variazioni = [
      { giorno = 21; nuovo_piano = None };
      { giorno = 11; nuovo_piano = Some "Plus" };
    ];
  }] in
  List.iter (fun f ->
    Printf.printf "Abbonamento: %s\n" f.abbonamento;
    List.iter (fun r ->
      Printf.printf "%s: giorni %d-%d (%d), imponibile %Ld, IVA %Ld, totale %Ld centesimi\n"
        r.piano r.primo_giorno r.ultimo_giorno r.giorni r.imponibile r.iva r.totale
    ) f.righe;
    Printf.printf "Totali: imponibile %Ld, IVA %Ld, da pagare %Ld centesimi\n"
      f.totale_imponibile f.totale_iva f.importo_da_pagare
  ) (fattura_periodo ~giorni_periodo:30 ~catalogo abbonamenti)
