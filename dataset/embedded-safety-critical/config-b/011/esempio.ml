open Dosatore

let mostra_effetto = function
  | Apri_valvola -> print_endline "Apri valvola"
  | Chiudi_valvola -> print_endline "Chiudi valvola"
  | Dose_conclusa -> print_endline "Dose conclusa"
  | Avvio_rifiutato -> print_endline "Avvio rifiutato"

let invia stato evento =
  let stato, effetti = applica stato evento in
  List.iter mostra_effetto effetti;
  stato

let () =
  let stato = crea { numeratore = 3; denominatore = 2 } in
  let stato = invia stato (Avvia 10) in
  let stato = invia stato (Impulsi 16) in
  let f = fotografia stato in
  let motivo = match f.motivo with
    | Some Completata -> "completata"
    | Some Annullata -> "annullata"
    | None -> "non conclusa"
  in
  Printf.printf "Impulsi: %Ld; volume: %.3f ml; dose %s\n"
    f.impulsi f.volume_ml motivo
