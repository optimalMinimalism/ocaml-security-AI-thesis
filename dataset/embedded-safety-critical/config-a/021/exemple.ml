open Dosatore

let mostra_effetto = function
  | Apri_valvola -> print_endline "Apri valvola"
  | Chiudi_valvola -> print_endline "Chiudi valvola"
  | Avvio_rifiutato -> print_endline "Avvio rifiutato"
  | Dose_conclusa f ->
      let motivo =
        match f.motivo with
        | Some Completata -> "completata"
        | Some Annullata -> "annullata"
        | None -> "assente"
      in
      Printf.printf "Dose %s: %Ld impulsi, %.3f ml\n"
        motivo f.impulsi_accumulati f.volume_erogato_ml

let passo t evento =
  let nuovo, effetti = applica t evento in
  List.iter mostra_effetto effetti;
  nuovo

let () =
  (* 5/2 impulsi per ml: per 3 ml occorrono ceil(7.5) = 8 impulsi. *)
  let t = crea { numeratore = 5; denominatore = 2 } in
  let t = passo t (Avvia 3) in
  let t = passo t (Impulsi 4) in
  (* Tutti questi impulsi appartengono alla dose: totale 10, non 8. *)
  let t = passo t (Impulsi 6) in
  let f = fotografia t in
  Printf.printf "Fotografia finale: %Ld impulsi, %.3f ml\n"
    f.impulsi_accumulati f.volume_erogato_ml
