open Piano_prestito

let base : parametri = {
  capitale_iniziale = 120000L;
  durata_mesi = 4;
  tassi_annuali = [1200L; 1200L; 2400L; 2400L];
  versamenti_anticipati = [{ mese = 2; importo = 30000L }];
  modalita = Mantieni_quota;
}

let () =
  let a = simula base in
  assert (a.riepilogo.interessi_totali = 2700L);
  assert (a.riepilogo.mese_estinzione = 3);
  let b = simula { base with modalita = Ricalcola_quota } in
  assert (b.riepilogo.interessi_totali = 3000L);
  assert (b.riepilogo.mese_estinzione = 4);
  let c = simula {
    base with
    capitale_iniziale = 2L;
    durata_mesi = 3;
    tassi_annuali = [0L; 0L; 0L];
    versamenti_anticipati = [];
  } in
  assert (List.map (fun (r : riga) -> r.quota_capitale_ordinaria)
    c.righe = [0L; 0L; 2L]);
  let d = simula {
    base with
    versamenti_anticipati = [
      { mese = 1; importo = 100000L };
      { mese = 1; importo = 1000L };
      { mese = 4; importo = 700L };
    ];
  } in
  assert (List.length d.righe = 1);
  assert (d.riepilogo.versamenti_anticipati_effettivi = 90000L);
  assert (d.riepilogo.versamenti_anticipati_non_utilizzati = 11700L);
  let prima = List.hd d.righe in
  assert (prima.versamento_anticipato_non_utilizzato = 11000L);
  let interesse tasso =
    let p = simula {
      capitale_iniziale = 1L;
      durata_mesi = 1;
      tassi_annuali = [tasso];
      versamenti_anticipati = [];
      modalita = Mantieni_quota;
    } in
    p.riepilogo.interessi_totali
  in
  assert (interesse 60000L = 1L);
  assert (interesse (-60000L) = 0L);
  print_endline "Test superati."
