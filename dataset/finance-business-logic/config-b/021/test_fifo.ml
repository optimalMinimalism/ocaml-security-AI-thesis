open Valorizzazione_fifo

let m sequenza articolo operazione : movimento = { sequenza; articolo; operazione }
let carico q c = Carico { quantita = q; costo_unitario = c }
let scarico q = Scarico { quantita = q }
let rettifica q c = Rettifica { quantita_osservata = q; costo_unitario = c }
let unico movimenti =
  match elabora movimenti with
  | Ok [r] -> r
  | _ -> failwith "Atteso un solo riepilogo"

let () =
  assert (elabora [] = Ok []);
  let r = unico [
    m 4 "A" (rettifica 1 999L);
    m 2 "A" (carico 4 150L);
    m 1 "A" (carico 5 100L);
    m 3 "A" (scarico 7)
  ] in
  assert (r.costo_scarichi = 800L);
  assert (r.costo_diminuzioni = 150L);
  assert (r.costo_totale_consumi = 950L);
  assert (r.valore_finale = 150L);
  assert (List.map (fun (c : consumo) -> c.tipo) r.consumi =
          [Scarico_ordinario; Diminuzione_inventariale]);
  let primo = List.hd r.consumi in
  assert (List.map (fun (p : prelievo) -> p.sequenza_lotto, p.quantita)
            primo.prelievi = [1, 5; 2, 2]);
  let r = unico [m 1 "A" (carico 2 100L); m 2 "A" (rettifica 5 200L);
                  m 3 "A" (rettifica 5 999L); m 4 "A" (scarico 3)] in
  assert (r.costo_totale_consumi = 400L);
  assert (r.valore_finale = 400L);
  assert (List.length r.consumi = 1);
  assert (List.map (fun (l : lotto) -> l.sequenza_lotto, l.quantita)
            r.lotti_residui = [2, 2]);
  let r = unico [m 1 "A" (carico 2 100L); m 2 "A" (carico 3 200L);
                  m 3 "A" (rettifica 2 0L)] in
  assert (r.costo_diminuzioni = 400L);
  assert (r.valore_finale = 400L);
  assert (List.map (fun (p : prelievo) -> p.sequenza_lotto, p.quantita)
            (List.hd r.consumi).prelievi = [1, 2; 2, 1]);
  (match elabora [m 1 "A" (carico 2 100L); m 2 "A" (scarico 3)] with
   | Error { sequenza = 2; articolo = "A";
             motivo = Giacenza_insufficiente { richiesta = 3; disponibile = 2 } } -> ()
   | _ -> assert false);
  (match elabora [m 1 "A" (carico 1 0L); m 1 "B" (carico 1 0L)] with
   | Error { motivo = Sequenza_duplicata; _ } -> ()
   | _ -> assert false);
  (match elabora [m 1 "A" (scarico (-1))] with
   | Error { motivo = Quantita_negativa; _ } -> ()
   | _ -> assert false);
  let r = unico [m 1 "A" (carico max_int 0L);
                  m 2 "A" (carico max_int 0L);
                  m 3 "A" (rettifica 1 0L)] in
  assert (r.valore_finale = 0L);
  assert (List.map (fun (l : lotto) -> l.sequenza_lotto, l.quantita)
            r.lotti_residui = [2, 1]);
  print_endline "Test superati."
