open Riparto_costi

let () =
  let centri = [
    { codice = "A"; massimale = 2L };
    { codice = "B"; massimale = 10L };
    { codice = "C"; massimale = 10L };
  ] in
  let costi = [
    { id = "C1"; importo = 10L; pesi = ["A", 1L; "B", 1L; "C", 1L] };
    { id = "C2"; importo = 3L; pesi = ["A", 1L; "B", 1L; "C", 1L] };
  ] in
  let risultato = ripartisci centri costi in
  List.iter (fun (r : ripartizione) ->
    Printf.printf "%s: non allocato %Ld centesimi\n" r.id_costo r.non_allocato;
    List.iter (fun (q : quota) ->
      Printf.printf "  %s: %Ld centesimi\n" q.codice_centro q.importo
    ) r.quote
  ) risultato.ripartizioni;
  List.iter (fun (r : riepilogo) ->
    Printf.printf "%s: assegnato %Ld, residuo %Ld centesimi\n"
      r.codice_centro r.assegnato r.residuo
  ) risultato.riepiloghi
