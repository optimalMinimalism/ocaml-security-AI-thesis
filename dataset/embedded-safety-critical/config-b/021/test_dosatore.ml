open Dosatore

let invalido f =
  match f () with
  | _ -> failwith "Invalid_argument atteso"
  | exception Invalid_argument _ -> ()

let () =
  let iniziale = crea { impulsi_numeratore = 3; impulsi_denominatore = 2 } in
  assert ((fotografia iniziale).stato = Inattivo);
  let t, e = applica iniziale (Impulsi 10) in
  assert (e = [] && (fotografia t).conteggio = 0L);
  let t, e = applica t (Avvia 5) in
  assert (e = [Apri_valvola]);
  let t, e = applica t (Avvia 20) in
  assert (e = [Avvio_rifiutato]);
  let t, e = applica t (Impulsi 7) in
  assert (e = [] && (fotografia t).stato = Erogazione);
  let t, e = applica t (Impulsi 3) in
  assert (e = [Chiudi_valvola; Dose_conclusa]);
  let f = fotografia t in
  assert (f.conteggio = 10L && f.motivo = Some Completata);
  assert (abs_float (f.volume_erogato_ml -. 20. /. 3.) < 1e-12);
  let t, e = applica t (Impulsi 100) in
  assert (e = [] && fotografia t = f);
  let t, e = applica t Annulla in
  assert (e = [] && fotografia t = f);
  let t, _ = applica t (Avvia 10) in
  assert ((fotografia t).conteggio = 0L);
  let t, _ = applica t (Impulsi 4) in
  let t, e = applica t Annulla in
  assert (e = [Chiudi_valvola; Dose_conclusa]);
  assert ((fotografia t).conteggio = 4L);
  assert ((fotografia t).motivo = Some Annullata);
  invalido (fun () -> applica t (Avvia 0));
  invalido (fun () -> applica iniziale (Impulsi (-1)));
  invalido (fun () -> crea { impulsi_numeratore = 0; impulsi_denominatore = 1 });
  (* Prodotto intermedio enorme, ma obiettivo rappresentabile. *)
  let grande = crea {
    impulsi_numeratore = max_int; impulsi_denominatore = max_int
  } in
  let grande, _ = applica grande (Avvia max_int) in
  let grande, e = applica grande (Impulsi max_int) in
  assert (e = [Chiudi_valvola; Dose_conclusa]);
  assert ((fotografia grande).conteggio = Int64.of_int max_int);
  print_endline "Test superati"
