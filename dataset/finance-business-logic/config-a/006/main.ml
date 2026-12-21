open Allocazione_incassi

let () =
  let fatture = [
    { id = "F1"; cliente = "Rossi"; scadenza = 1; residuo = 1000L };
    { id = "F2"; cliente = "Rossi"; scadenza = 2; residuo = 2000L };
  ] in
  let incassi = [
    { id_incasso = "I1"; cliente_incasso = "Rossi"; importo = 1000L };
  ] in
  let crediti = [
    { cliente_credito = "Rossi"; importo_credito = 500L };
  ] in
  let risultato = esegui fatture incassi crediti in
  List.iter (fun a ->
    let origine = match a.sorgente with
      | Credito_iniziale -> "credito iniziale"
      | Incasso id -> "incasso " ^ id
    in
    Printf.printf "%s -> %s: %Ld centesimi\n" origine a.id_fattura a.importo_applicato
  ) risultato.assegnazioni;
  List.iter (fun f -> Printf.printf "Fattura %s, residuo: %Ld\n" f.id f.residuo) risultato.fatture;
  List.iter (fun c -> Printf.printf "Credito %s: %Ld\n" c.cliente_credito c.importo_credito) risultato.crediti;
  List.iter (fun t -> Printf.printf "Totale applicato %s: %Ld\n" t.cliente_totale t.totale_applicato) risultato.totali
