(* Eseguire con: dune exec ./esempio.exe *)
open Dosatore

let () =
  let t = crea { numeratore = 2; denominatore = 1 } in
  let t, _ = applica t (Avvia 5) in
  let t, _ = applica t (Impulsi 12) in
  let f = fotografia t in
  match f.stato with
  | Terminata Completata ->
      Printf.printf "Dose completata: %Ld impulsi, %.2f ml\n" f.impulsi f.volume_ml
  | Terminata Annullata -> print_endline "Dose annullata"
  | Inattivo | Erogazione -> print_endline "Dose non ancora conclusa"
