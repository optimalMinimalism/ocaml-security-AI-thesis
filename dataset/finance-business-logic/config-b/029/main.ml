open Liquidazione_iva

let () =
  let demande : richiesta = {
    periodes = [
      { identifiant = "2026-01"; debut = "2026-01-01"; fin = "2026-01-31" };
      { identifiant = "2026-02"; debut = "2026-02-01"; fin = "2026-02-28" };
      { identifiant = "2026-03"; debut = "2026-03-01"; fin = "2026-03-31" };
    ];
    factures = [
      { id_facture = "V1"; date_facture = "2026-01-10";
        type_facture = Vente; iva = 500L };
      { id_facture = "A1"; date_facture = "2026-01-12";
        type_facture = Achat 5000; iva = 201L };
      { id_facture = "V2"; date_facture = "2026-02-10";
        type_facture = Vente; iva = 500L };
    ];
    notes_credit = [
      { id_note = "N1"; date_note = "2026-02-15";
        reference_facture = "A1"; iva_rectifiee = 101L };
    ];
    credit_initial = 0L;
    dette_initiale = 200L;
    seuil_versement = 1000L;
  } in
  try
    let resultats = calcola demande in
    (match resultats with
     | [janvier; fevrier; mars] ->
         assert (janvier.iva_achats_deductible = 101L);
         assert (janvier.dette_a_reporter = 599L);
         assert (fevrier.iva_achats_deductible = -51L);
         assert (fevrier.versement = 1150L);
         assert (mars.solde_avant_versement = 0L)
     | _ -> assert false);
    Printf.printf "Importi in centesimi\n";
    List.iter (fun (p : prospetto) ->
      Printf.printf
        "%s: vendite=%Ld acquisti=%Ld credito_in=%Ld debito_in=%Ld saldo=%Ld versamento=%Ld credito_out=%Ld debito_out=%Ld\n"
        p.periode.identifiant p.iva_ventes p.iva_achats_deductible
        p.credit_initial p.dette_initiale p.solde_avant_versement
        p.versement p.credit_a_reporter p.dette_a_reporter
    ) resultats
  with Erreur message ->
    Printf.eprintf "Errore: %s\n" message;
    exit 1
