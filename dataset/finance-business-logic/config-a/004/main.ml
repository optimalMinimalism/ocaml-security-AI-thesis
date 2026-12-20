open Fatturazione_piani

let () =
  let catalogo : piano list = [
    { id_piano = "base"; prezzo_mensile = 3000L; iva_bp = 2200 };
    { id_piano = "premium"; prezzo_mensile = 6000L; iva_bp = 1000 };
  ] in
  let abbonamenti : abbonamento list = [
    { id_abbonamento = "cliente-1";
      piano_iniziale = Some "base";
      sconto_bp = 1000 };
  ] in
  (* Variazioni volutamente disordinate. Quella del giorno 5 non spezza
     la riga, perché ripete il piano già attivo. *)
  let variazioni : variazione list = [
    { abbonamento = "cliente-1"; giorno = 21; nuovo_piano = None };
    { abbonamento = "cliente-1"; giorno = 11;
      nuovo_piano = Some "premium" };
    { abbonamento = "cliente-1"; giorno = 5;
      nuovo_piano = Some "base" };
  ] in
  let fatture =
    fattura_periodo ~giorni_periodo:30 ~catalogo ~abbonamenti ~variazioni
  in
  List.iter
    (fun (f : fattura) ->
      Printf.printf "Fattura %s (importi in centesimi)\n" f.abbonamento;
      List.iter
        (fun (r : riga) ->
          Printf.printf
            "%s: giorni %d-%d (%d), imponibile=%Ld IVA=%Ld totale=%Ld\n"
            r.piano r.primo_giorno r.ultimo_giorno r.giorni
            r.imponibile r.iva r.totale)
        f.righe;
      Printf.printf "Totali: imponibile=%Ld IVA=%Ld da pagare=%Ld\n"
        f.imponibile f.iva f.totale)
    fatture
