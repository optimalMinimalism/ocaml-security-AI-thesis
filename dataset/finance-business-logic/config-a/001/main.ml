open Allocazione_incassi

let () =
  let fatture : fattura list = [
    { id_fattura = "F002"; cliente = "Alfa";
      scadenza = 20; residuo = 1500L };
    { id_fattura = "F001"; cliente = "Alfa";
      scadenza = 10; residuo = 1000L };
  ] in
  let incassi : incasso list = [
    { id_incasso = "I001"; cliente = "Alfa"; importo = 2600L };
  ] in
  let crediti_iniziali : credito_cliente list = [
    { cliente = "Alfa"; credito = 200L };
  ] in
  let risultato = esegui ~fatture ~incassi ~crediti_iniziali in
  List.iter
    (fun (a : assegnazione) ->
      let sorgente = match a.sorgente with
        | Credito_iniziale -> "credito iniziale"
        | Incasso id -> "incasso " ^ id
      in
      Printf.printf "Assegnazione: %s | %s | %s | %Ld centesimi\n"
        sorgente a.cliente a.id_fattura a.importo_applicato)
    risultato.assegnazioni;
  List.iter
    (fun (f : fattura) ->
      Printf.printf "Fattura: %s | residuo %Ld centesimi\n"
        f.id_fattura f.residuo)
    risultato.fatture;
  List.iter
    (fun (c : credito_cliente) ->
      Printf.printf "Credito finale: %s | %Ld centesimi\n"
        c.cliente c.credito)
    risultato.crediti_finali;
  List.iter
    (fun (t : totale_cliente) ->
      Printf.printf "Totale applicato: %s | %Ld centesimi\n"
        t.cliente t.totale_applicato)
    risultato.totali_applicati
