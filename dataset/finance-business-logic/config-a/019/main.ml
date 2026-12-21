(* Esecuzione: dune exec ./main.exe. Serve OCaml 5.x e Dune; nessuna libreria esterna. *)
open Liquidazione_iva

let richiesta = {
  periodi = [
    { id = "gennaio"; data_inizio = "2026-01-01"; data_fine = "2026-01-31" };
    { id = "febbraio"; data_inizio = "2026-02-01"; data_fine = "2026-02-28" };
    { id = "marzo"; data_inizio = "2026-03-01"; data_fine = "2026-03-31" };
  ];
  fatture = [
    { id = "V1"; data_contabile = "2026-01-10"; tipo = Vendita; iva = 5000L };
    { id = "V2"; data_contabile = "2026-02-10"; tipo = Vendita; iva = 8000L };
  ];
  note_credito = [
    { id = "N1"; data_contabile = "2026-02-15"; fattura_id = "V1"; iva_rettificata = 1000L };
  ];
  credito_iniziale = 0L;
  debito_iniziale = 0L;
  soglia_minima = 10000L;
}

let () =
  List.iter (fun (p : prospetto) ->
    Printf.printf "%s: vendite=%Ld acquisti=%Ld credito_iniziale=%Ld debito_iniziale=%Ld saldo=%Ld versamento=%Ld credito=%Ld debito=%Ld\n"
      p.periodo.id p.iva_vendite p.iva_acquisti_detraibile p.credito_iniziale
      p.debito_iniziale p.saldo_prima_versamento p.versamento
      p.credito_da_riportare p.debito_da_riportare
  ) (calcola richiesta)
