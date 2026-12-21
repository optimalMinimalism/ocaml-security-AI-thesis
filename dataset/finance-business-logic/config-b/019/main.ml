open Liquidazione_iva

let richiesta = {
  periodi = [
    { id_periodo = "gennaio"; data_inizio = "2026-01-01"; data_fine = "2026-01-31" };
    { id_periodo = "febbraio"; data_inizio = "2026-02-01"; data_fine = "2026-02-28" };
    { id_periodo = "marzo"; data_inizio = "2026-03-01"; data_fine = "2026-03-31" };
  ];
  fatture = [
    { id_fattura = "V1"; data_fattura = "2026-01-10"; tipo = Vendita; iva = 5000L };
    { id_fattura = "A1"; data_fattura = "2026-02-10"; tipo = Acquisto 5000; iva = 2000L };
  ];
  note_credito = [
    { id_nota = "N1"; data_nota = "2026-02-15"; fattura_riferimento = "V1"; iva_rettificata = 1000L };
  ];
  credito_iniziale = 0L;
  debito_iniziale = 0L;
  soglia_minima = 6000L;
}

let () =
  List.iter
    (fun p ->
      Printf.printf
        "%s: vendite=%Ld acquisti=%Ld credito_iniziale=%Ld debito_iniziale=%Ld saldo=%Ld versamento=%Ld credito_riportato=%Ld debito_riportato=%Ld\n"
        p.periodo.id_periodo p.iva_vendite p.iva_acquisti_detraibile
        p.credito_iniziale_periodo p.debito_iniziale_periodo
        p.saldo_prima_versamento p.versamento p.credito_da_riportare
        p.debito_da_riportare)
    (calcola richiesta)
