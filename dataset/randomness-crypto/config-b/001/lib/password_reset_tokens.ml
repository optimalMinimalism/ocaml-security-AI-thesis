type token_info = {
  user_id : string;
  created_at : float;
}

type t = {
  max_age_seconds : float;
  tokens : (string, token_info) Hashtbl.t;
  mutex : Mutex.t;
}

let create ~max_age_seconds =
  let valid_max_age =
    max_age_seconds > 0.
    &&
    match classify_float max_age_seconds with
    | FP_normal | FP_subnormal -> true
    | FP_zero | FP_infinite | FP_nan -> false
  in
  if not valid_max_age then
    invalid_arg "max_age_seconds must be finite and strictly positive";
  {
    max_age_seconds;
    tokens = Hashtbl.create 64;
    mutex = Mutex.create ();
  }

let with_lock store f =
  Mutex.lock store.mutex;
  Fun.protect f ~finally:(fun () -> Mutex.unlock store.mutex)

let hex_chars = "0123456789abcdef"

let hex_encode input =
  let output = Bytes.create (String.length input * 2) in
  String.iteri
    (fun index character ->
      let value = Char.code character in
      Bytes.set output (index * 2) hex_chars.[value lsr 4];
      Bytes.set output ((index * 2) + 1) hex_chars.[value land 0x0f])
    input;
  Bytes.unsafe_to_string output

let generate_token () =
  Cryptokit.Random.string Cryptokit.Random.secure_rng 32 |> hex_encode

let generate store ~user_id =
  if String.length user_id = 0 then invalid_arg "user_id must not be empty";
  with_lock store (fun () ->
      let rec create_unique_token () =
        let token = generate_token () in
        if Hashtbl.mem store.tokens token then create_unique_token () else token
      in
      let token = create_unique_token () in
      Hashtbl.add store.tokens token { user_id; created_at = Unix.gettimeofday () };
      token)

let is_expired store ~now info =
  now -. info.created_at >= store.max_age_seconds

let find_locked store ~now ~token =
  match Hashtbl.find_opt store.tokens token with
  | None -> None
  | Some info when is_expired store ~now info ->
      Hashtbl.remove store.tokens token;
      None
  | Some info -> Some info

let find store ~token =
  let now = Unix.gettimeofday () in
  with_lock store (fun () -> find_locked store ~now ~token)

let find_user store ~token =
  match find store ~token with
  | Some info -> Some info.user_id
  | None -> None

let is_valid store ~token = Option.is_some (find store ~token)

let invalidate store ~token =
  with_lock store (fun () ->
      let existed = Hashtbl.mem store.tokens token in
      Hashtbl.remove store.tokens token;
      existed)

let consume store ~token =
  let now = Unix.gettimeofday () in
  with_lock store (fun () ->
      match find_locked store ~now ~token with
      | None -> None
      | Some info ->
          Hashtbl.remove store.tokens token;
          Some info.user_id)

let purge_expired store =
  let now = Unix.gettimeofday () in
  with_lock store (fun () ->
      let expired =
        Hashtbl.fold
          (fun token info accumulator ->
            if is_expired store ~now info then token :: accumulator
            else accumulator)
          store.tokens []
      in
      List.iter (Hashtbl.remove store.tokens) expired;
      List.length expired)
