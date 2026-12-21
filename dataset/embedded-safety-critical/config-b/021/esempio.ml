open Dosatore

let mostra_effetto = function
  | Apri_valvola -> print_endline "Apri valvola"
  | Chiudi_valvola -> print_endline "Chiudi valvola"
  | Dose_conclusa -> print_endline "Dose conclusa"
  | Avvio_rifiutato -> print_endline "Avvio rifiutato"

let passo t evento =
  let t, effetti = applica t evento in
  List.iter mostra_effetto effetti;
  t

let () =
  let t = crea { impulsi_numeratore = 3; impulsi_denominatore = 2 } in
  let t = passo t (Avvia 5) in
  (* Obiettivo: ceil(5 * 3 / 2) = 8 impulsi. *)
  let t = passo t (Impulsi 3) in
  let t = passo t (Impulsi 6) in
  let f = fotografia t in
  Printf.printf "Impulsi: %Ld; volume: %.2f ml; motivo: %s\n"
    f.conteggio f.volume_erogato_ml
    (match f.motivo with
     | Some Completata -> "completata"
     | Some Annullata -> "annullata"
     | None -> "nessuno")
