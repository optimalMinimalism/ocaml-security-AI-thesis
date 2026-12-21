open Lwt.Infix

let simulated name delay response : First_offer.provider =
  { name; fetch = (fun () -> Lwt_unix.sleep delay >|= fun () -> response) }

let () =
  let providers =
    [ simulated "lento" 1.0 (Ok 19.90);
      simulated "rapido" 0.1 (Ok 24.50);
      simulated "errore" 0.05 (Error "non disponibile") ]
  in
  let outcome = Lwt_main.run (First_offer.select ~timeout_s:2.0 providers) in
  match outcome with
  | First_offer.Winner (name, price) ->
      Printf.printf "Offerta: %s, %.2f\n" name price
  | First_offer.All_failed errors ->
      List.iter (fun (name, error) -> Printf.printf "%s: %s\n" name error) errors
  | First_offer.Timed_out -> print_endline "Tempo scaduto"
