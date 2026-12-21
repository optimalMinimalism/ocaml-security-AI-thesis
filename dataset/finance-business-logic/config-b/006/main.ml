open Allocazione_incassi

let () =
  let fatture : fattura list = [
    { id_fattura = "F2"; cliente = "Rossi"; scadenza = 20; residuo = 8000L };
    { id_fattura = "F1"; cliente = "Rossi"; scadenza = 10; residuo = 5000L };
  ] in
  let incassi : incasso list = [
    { id_incasso = "I1"; cliente = "Rossi"; importo = 6000L };
  ] in
  let crediti : credito list = [
    { cliente = "Rossi"; importo = 2000L };
  ] in
  let risultato = esegui fatture incassi crediti in
  List.iter
    (fun (a : assegnazione) ->
      let sorgente = match a.sorgente with
        | Credito_iniziale -> "credito iniziale"
        | Incasso id -> "incasso " ^ id
      in
      Printf.printf "Assegnazione: %s -> %s (%s): %Ld centesimi\n"
        sorgente a.id_fattura a.cliente a.importo)
    risultato.assegnazioni;
  List.iter
    (fun (f : fattura) ->
      Printf.printf "Fattura %s: residuo %Ld centesimi\n" f.id_fattura f.residuo)
    risultato.fatture;
  List.iter
    (fun (c : credito) ->
      Printf.printf "Credito %s: %Ld centesimi\n" c.cliente c.importo)
    risultato.crediti;
  List.iter
    (fun (t : totale_cliente) ->
      Printf.printf "Totale applicato %s: %Ld centesimi\n" t.cliente t.applicato)
    risultato.totali_applicati
