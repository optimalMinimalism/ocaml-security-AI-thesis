open Riparto_costi

let () =
  let centri = [
    { codice = "A"; massimale = 200L };
    { codice = "B"; massimale = 1000L };
    { codice = "C"; massimale = 1000L };
  ] in
  let costi = [
    { id = "affitto"; importo = 701L;
      pesi = [("A", 1L); ("B", 1L); ("C", 1L)] };
    { id = "servizi"; importo = 101L;
      pesi = [("A", 1L); ("B", 1L); ("C", 1L)] };
  ] in
  let risultato = ripartisci centri costi in
  List.iter
    (fun (r : ripartizione) ->
      Printf.printf "%s:\n" r.id_costo;
      List.iter
        (fun (q : quota) ->
          Printf.printf "  %s: %Ld centesimi\n" q.codice_centro q.assegnato)
        r.quote;
      Printf.printf "  non allocato: %Ld centesimi\n" r.non_allocato)
    risultato.ripartizioni;
  List.iter
    (fun (r : riepilogo) ->
      Printf.printf "%s: totale %Ld, residuo %Ld centesimi\n"
        r.codice_centro r.totale_assegnato r.capacita_residua)
    risultato.riepiloghi
