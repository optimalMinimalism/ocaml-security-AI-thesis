open Riparto_costi

let () =
  let centri = [
    { codice = "A"; massimale = 100L };
    { codice = "B"; massimale = 1000L };
    { codice = "C"; massimale = 1000L };
  ] in
  let costi = [
    { id = "C1"; importo = 503L;
      pesi = ["C", 1L; "B", 1L; "A", 1L] };
    { id = "C2"; importo = 5L;
      pesi = ["A", 1L; "B", 1L; "C", 1L] };
  ] in
  let risultato = ripartisci centri costi in
  List.iter
    (fun r ->
      Printf.printf "%s:\n" r.id_costo;
      List.iter
        (fun q -> Printf.printf "  %s: %Ld centesimi\n" q.centro q.assegnato)
        r.quote;
      Printf.printf "  Non allocato: %Ld\n" r.non_allocato)
    risultato.ripartizioni;
  List.iter
    (fun r ->
      Printf.printf "%s: totale=%Ld, residuo=%Ld\n"
        r.codice_centro r.totale r.residuo)
    risultato.riepiloghi
