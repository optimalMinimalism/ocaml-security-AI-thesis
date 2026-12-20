open Allocazione_incassi

let () =
  let fatture : fattura list = [
    { id_fattura = "F2"; cliente = "C1"; scadenza = 20; residuo = 8000L };
    { id_fattura = "F1"; cliente = "C1"; scadenza = 10; residuo = 10000L };
  ] in
  let incassi : incasso list = [
    { id_incasso = "I1"; cliente = "C1"; importo = 20000L };
  ] in
  let crediti_iniziali : credito list = [
    { cliente = "C1"; importo = 3000L };
  ] in
  let r = esegui ~fatture ~incassi ~crediti_iniziali in
  List.iter
    (fun (a : assegnazione) ->
      let origine = match a.sorgente with
        | Credito_iniziale c -> "credito iniziale " ^ c
        | Incasso id -> "incasso " ^ id
      in
      Printf.printf "%s -> %s: %Ld\n" origine a.id_fattura a.importo)
    r.assegnazioni;
  List.iter
    (fun (f : fattura) ->
      Printf.printf "Fattura %s: residuo %Ld\n" f.id_fattura f.residuo)
    r.fatture;
  List.iter
    (fun (c : credito) ->
      Printf.printf "Credito %s: %Ld\n" c.cliente c.importo)
    r.crediti_finali;
  List.iter
    (fun (t : totale_applicato) ->
      Printf.printf "Applicato %s: %Ld\n" t.cliente t.importo)
    r.totali_applicati
