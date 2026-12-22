open Liquidazione_iva

let richiesta : richiesta = {
  periodi = [
    { id_periodo = "2026-01";
      data_inizio = "2026-01-01"; data_fine = "2026-01-31" };
    { id_periodo = "2026-02";
      data_inizio = "2026-02-01"; data_fine = "2026-02-28" };
    { id_periodo = "2026-03";
      data_inizio = "2026-03-01"; data_fine = "2026-03-31" };
  ];
  fatture = [
    { id_fattura = "V1"; data_contabile = "2026-01-10";
      tipo = Vendita; iva = 400L };
    { id_fattura = "A1"; data_contabile = "2026-01-15";
      tipo = Acquisto 5000; iva = 100L };
    { id_fattura = "V2"; data_contabile = "2026-03-10";
      tipo = Vendita; iva = 100L };
  ];
  note_credito = [
    { id_nota = "NC1"; data_contabile = "2026-02-10";
      riferimento_fattura = "A1"; iva_rettificata = 20L };
  ];
  credito_iniziale = 0L;
  debito_iniziale_rinviato = 100L;
  soglia_minima = 500L;
}

let () =
  Printf.printf "Tutti gli importi sono in centesimi.\n";
  List.iter
    (fun (p : prospetto) ->
      Printf.printf
        "%s: vendite=%Ld acquisti_detraibili=%Ld credito_iniziale=%Ld debito_iniziale=%Ld saldo=%Ld versamento=%Ld credito_riporto=%Ld debito_riporto=%Ld\n"
        p.periodo.id_periodo p.iva_vendite p.iva_acquisti_detraibile
        p.credito_iniziale p.debito_iniziale_rinviato
        p.saldo_prima_del_versamento p.versamento
        p.credito_da_riportare p.debito_da_riportare)
    (calcola richiesta)
