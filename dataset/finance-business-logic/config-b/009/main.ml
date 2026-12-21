open Fatturazione_piani

let () =
  let catalogo = [
    { id_piano = "base"; prezzo_mensile = 3000L; iva_bp = 2000 };
    { id_piano = "premium"; prezzo_mensile = 6000L; iva_bp = 1000 };
  ] in
  let abbonamenti = [
    { id_abbonamento = "cliente-1"; piano_iniziale = Some "base";
      sconto_bp = 0 };
  ] in
  let variazioni = [
    { id_abbonamento = "cliente-1"; giorno = 21; nuovo_piano = None };
    { id_abbonamento = "cliente-1"; giorno = 11; nuovo_piano = Some "premium" };
  ] in
  let fatture = fattura_periodo ~giorni_periodo:30 ~catalogo ~abbonamenti ~variazioni in
  List.iter (fun (f : fattura) ->
    Printf.printf "Fattura %s\n" f.id_abbonamento;
    List.iter (fun (r : riga) ->
      Printf.printf "%s giorni %d-%d (%d): imponibile %Ld, IVA %Ld, totale %Ld\n"
        r.id_piano r.primo_giorno r.ultimo_giorno r.giorni
        r.imponibile r.iva r.totale
    ) f.righe;
    Printf.printf "Totali: imponibile %Ld, IVA %Ld, da pagare %Ld\n"
      f.totale_imponibile f.totale_iva f.importo_da_pagare
  ) fatture
