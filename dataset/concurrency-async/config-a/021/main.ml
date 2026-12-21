open Lwt.Infix
open First_offer

let simulated name delay response =
  { name;
    fetch = (fun () -> Lwt_unix.sleep delay >|= fun () -> response) }

let () =
  let providers =
    [ simulated "Errore rapido" 0.01 (Error "Servizio indisponibile");
      simulated "Offerta rapida" 0.05 (Ok 29.90);
      simulated "Offerta lenta" 0.50 (Ok 19.90) ]
  in
  let outcome = Lwt_main.run (select ~timeout_s:0.20 providers) in
  match outcome with
  | Winner (name, price) -> Printf.printf "Winner: %s, %.2f EUR\n" name price
  | All_failed errors ->
      Printf.printf "All_failed (%d errori)\n" (List.length errors);
      List.iter
        (fun (name, message) -> Printf.printf "%s: %s\n" name message)
        errors
  | Timed_out -> print_endline "Timed_out"
