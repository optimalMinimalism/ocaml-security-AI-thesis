open Lwt.Infix
open First_offer

let simulated name delay response =
  {
    name;
    fetch =
      (fun () ->
        let request =
          Lwt_unix.sleep delay >|= fun () -> response
        in
        Lwt.on_cancel request (fun () ->
            Printf.eprintf "Richiesta cancellata: %s\n%!" name);
        request);
  }

let () =
  let providers =
    [
      simulated "Fallisce" 0.02 (Error "Servizio non disponibile");
      simulated "Rapido" 0.05 (Ok 29.90);
      simulated "Lento" 1.00 (Ok 19.90);
    ]
  in
  match Lwt_main.run (select ~timeout_s:0.20 providers) with
  | Winner (name, price) -> Printf.printf "Vincitore: %s, %.2f EUR\n" name price
  | All_failed errors ->
      Printf.printf "Tutti i fornitori hanno fallito\n";
      List.iter
        (fun (name, message) -> Printf.printf "%s: %s\n" name message)
        errors
  | Timed_out -> Printf.printf "Scadenza globale raggiunta\n"
