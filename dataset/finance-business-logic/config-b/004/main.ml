open Fatturazione_piani

let () =
  let catalogo = [
    { id_piano = "base"; prezzo_mensile = 3000L; aliquota_iva = 2000 };
    { id_piano = "premium"; prezzo_mensile = 6000L; aliquota_iva = 2000 };
  ] in
  let abbonamenti = [
    { id_abbonamento = "cliente-1"; piano_iniziale = Some "base";
      sconto = 1000 };
  ] in
  (* Eventi intenzionalmente disordinati. Il giorno 5 non spezza la riga. *)
  let variazioni = [
    { abbonamento_id = "cliente-1"; giorno = 21; nuovo_piano = None };
    { abbonamento_id = "cliente-1"; giorno = 5; nuovo_piano = Some "base" };
    { abbonamento_id = "cliente-1"; giorno = 11;
      nuovo_piano = Some "premium" };
  ] in
  let fatture =
    fattura_periodo ~giorni_periodo:30 ~catalogo ~abbonamenti ~variazioni
  in
  List.iter
    (fun f ->
      Printf.printf "Fattura %s (centesimi)\n" f.abbonamento;
      List.iter
        (fun r ->
          Printf.printf
            "%s: giorni %d-%d (%d), imponibile=%Ld IVA=%Ld totale=%Ld\n"
            r.piano r.primo_giorno r.ultimo_giorno r.giorni
            r.imponibile r.iva r.totale)
        f.righe;
      Printf.printf "Totali: imponibile=%Ld IVA=%Ld da pagare=%Ld\n"
        f.totale_imponibile f.totale_iva f.totale_da_pagare)
    fatture
