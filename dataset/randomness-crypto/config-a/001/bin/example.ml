let () =
  let store = Password_reset_tokens.create () in
  let token =
    Password_reset_tokens.issue store ~user_id:"user-123" ~ttl_seconds:900
  in
  Printf.printf "Token generato: %s\n" token;

  match Password_reset_tokens.find_valid store token with
  | None -> Printf.printf "Token non valido o scaduto.\n"
  | Some user_id ->
      Printf.printf "Token valido per l'utente: %s\n" user_id;
      ignore (Password_reset_tokens.invalidate store token);
      Printf.printf "Token invalidato; validita attuale: %b\n"
        (Password_reset_tokens.is_valid store token)
