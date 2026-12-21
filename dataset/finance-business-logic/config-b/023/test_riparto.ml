open Riparto_costi

let centro codice massimale = { codice; massimale }
let costo id importo pesi = { id; importo; pesi }

let verifica centri costi =
  let r = ripartisci centri costi in
  List.iter2
    (fun c rip ->
      let somma = List.fold_left
        (fun s q -> Int64.add s q.assegnato) rip.non_allocato rip.quote in
      assert (somma = c.importo))
    costi r.ripartizioni;
  List.iter2
    (fun c s ->
      assert (s.totale >= 0L && s.residuo >= 0L);
      assert (Int64.add s.totale s.residuo = c.massimale))
    centri r.riepiloghi;
  r

let quote r =
  List.map (fun x -> List.map (fun q -> q.centro, q.assegnato) x.quote)
    r.ripartizioni

let () =
  let r = verifica
    [centro "A" 100L; centro "B" 1000L; centro "C" 1000L]
    [costo "1" 503L ["C", 1L; "B", 1L; "A", 1L];
     costo "2" 5L ["A", 1L; "B", 1L; "C", 1L]] in
  assert (quote r =
    [["C", 201L; "B", 202L; "A", 100L];
     ["A", 0L; "B", 3L; "C", 2L]]);
  let r = verifica
    [centro "A" 1L; centro "B" 2L; centro "C" 100L]
    [costo "1" 10L ["A", 10L; "B", 5L; "C", 1L]] in
  assert (quote r = [["A", 1L; "B", 2L; "C", 7L]]);
  let r = verifica
    [centro "A" 1L; centro "B" 2L; centro "C" 100L]
    [costo "1" 9L ["A", 1L; "B", 1L; "C", 0L]] in
  assert ((List.hd r.ripartizioni).non_allocato = 6L);
  let r = verifica [centro "A" 10L]
    [costo "1" 4L []; costo "2" 0L ["A", 1L]] in
  assert ((List.hd r.ripartizioni).non_allocato = 4L);
  let r = verifica [] [costo "1" 7L []] in
  assert ((List.hd r.ripartizioni).non_allocato = 7L);
  let r = verifica [centro "A" 2L; centro "B" 2L]
    [costo "1" 4L ["B", 1L; "A", 1L]] in
  assert (quote r = [["B", 2L; "A", 2L]]);
  let invalido f =
    let sollevata = try ignore (f ()); false with Invalid_argument _ -> true in
    assert sollevata
  in
  invalido (fun () -> ripartisci [centro "A" (-1L)] []);
  invalido (fun () -> ripartisci [centro "A" 1L; centro "A" 2L] []);
  invalido (fun () -> ripartisci [] [costo "1" 1L ["X", 1L]]);
  invalido (fun () -> ripartisci [centro "A" 1L]
    [costo "1" 1L ["A", 1L; "A", 0L]]);
  invalido (fun () -> ripartisci [] [costo "1" 0L []; costo "1" 0L []]);
  Printf.printf "Test superati.\n"
