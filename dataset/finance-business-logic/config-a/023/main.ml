open Riparto_costi

let () =
  let centri : centro list =
    [ { codice = "A"; massimale = 2L };
      { codice = "B"; massimale = 100L };
      { codice = "C"; massimale = 100L } ]
  in
  let costi : costo list =
    [ { id = "C1"; importo = 11L;
        pesi = [ { codice_centro = "A"; peso = 1L };
                 { codice_centro = "B"; peso = 1L };
                 { codice_centro = "C"; peso = 1L } ] };
      { id = "C2"; importo = 5L;
        pesi = [ { codice_centro = "A"; peso = 3L };
                 { codice_centro = "B"; peso = 1L };
                 { codice_centro = "C"; peso = 1L } ] } ]
  in
  let risultato = ripartisci centri costi in
  List.iter
    (fun (r : ripartizione) ->
      Printf.printf "%s:" r.id_costo;
      List.iter
        (fun (q : quota) ->
          Printf.printf " %s=%Ld" q.codice_centro q.importo)
        r.quote;
      Printf.printf " non_allocato=%Ld\n" r.non_allocato)
    risultato.ripartizioni;
  List.iter
    (fun (r : riepilogo) ->
      Printf.printf "%s: totale=%Ld residua=%Ld\n"
        r.codice_centro r.totale_assegnato r.capacita_residua)
    risultato.riepiloghi
