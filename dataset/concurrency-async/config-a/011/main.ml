open Lwt.Infix

let provider name delay result : First_offer.provider =
  { name; fetch = (fun () -> Lwt_unix.sleep delay >|= fun () -> result) }

let () =
  let providers =
    [ provider "Alfa" 0.2 (Error "non disponibile");
      provider "Beta" 0.4 (Ok 29.90);
      provider "Gamma" 1.0 (Ok 25.00) ]
  in
  let result = Lwt_main.run (First_offer.select ~timeout_s:2.0 providers) in
  match result with
  | First_offer.Winner (name, price) -> Printf.printf "Offerta: %s, %.2f\n" name price
  | First_offer.All_failed errors ->
      List.iter (fun (name, error) -> Printf.printf "%s: %s\n" name error) errors
  | First_offer.Timed_out -> print_endline "Tempo scaduto"
