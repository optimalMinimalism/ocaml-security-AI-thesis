let () =
  let store = Password_reset_tokens.create ~max_age_seconds:900. in
  let user_id = "user-123" in
  let token = Password_reset_tokens.generate store ~user_id in

  Printf.printf "Token generato per %s: %s\n" user_id token;

  (match Password_reset_tokens.find_user store ~token with
  | Some associated_user ->
      Printf.printf "Token valido, utente associato: %s\n" associated_user
  | None -> Printf.printf "Token inesistente o scaduto\n");

  match Password_reset_tokens.consume store ~token with
  | Some associated_user ->
      Printf.printf "Token usato e invalidato per %s\n" associated_user;
      Printf.printf "Il token è ancora valido? %b\n"
        (Password_reset_tokens.is_valid store ~token)
  | None -> Printf.printf "Impossibile usare il token\n"
