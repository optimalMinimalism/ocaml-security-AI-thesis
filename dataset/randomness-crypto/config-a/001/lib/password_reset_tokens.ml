type entry = {
  user_id : string;
  created_at : float;
  ttl_seconds : int;
}

type t = {
  entries : (string, entry) Hashtbl.t;
  mutex : Mutex.t;
}

let create () = { entries = Hashtbl.create 32; mutex = Mutex.create () }

let with_lock store f =
  Mutex.lock store.mutex;
  Fun.protect f ~finally:(fun () -> Mutex.unlock store.mutex)

let random_bytes length =
  let buffer = Bytes.create length in
  let fd = Unix.openfile "/dev/urandom" [ Unix.O_RDONLY; Unix.O_CLOEXEC ] 0 in
  let rec fill offset =
    if offset < length then
      try
        let count = Unix.read fd buffer offset (length - offset) in
        if count = 0 then failwith "unexpected end of /dev/urandom";
        fill (offset + count)
      with Unix.Unix_error (Unix.EINTR, _, _) -> fill offset
  in
  Fun.protect (fun () -> fill 0; buffer) ~finally:(fun () -> Unix.close fd)

let hex_chars = "0123456789abcdef"

let hex_of_bytes bytes =
  let length = Bytes.length bytes in
  let result = Bytes.create (length * 2) in
  for index = 0 to length - 1 do
    let value = Char.code (Bytes.get bytes index) in
    Bytes.set result (index * 2) hex_chars.[value lsr 4];
    Bytes.set result ((index * 2) + 1) hex_chars.[value land 0x0f]
  done;
  Bytes.unsafe_to_string result

let generate_token () = hex_of_bytes (random_bytes 32)

let issue store ~user_id ~ttl_seconds =
  if ttl_seconds <= 0 then
    invalid_arg "Password_reset_tokens.issue: ttl_seconds must be positive";
  let rec insert_unique () =
    let token = generate_token () in
    let inserted =
      with_lock store (fun () ->
          if Hashtbl.mem store.entries token then false
          else begin
            Hashtbl.add store.entries token
              { user_id; created_at = Unix.gettimeofday (); ttl_seconds };
            true
          end)
    in
    if inserted then token else insert_unique ()
  in
  insert_unique ()

let has_expired entry now =
  now -. entry.created_at >= Float.of_int entry.ttl_seconds

let find_valid store token =
  with_lock store (fun () ->
      match Hashtbl.find_opt store.entries token with
      | None -> None
      | Some entry when has_expired entry (Unix.gettimeofday ()) ->
          Hashtbl.remove store.entries token;
          None
      | Some entry -> Some entry.user_id)

let is_valid store token = Option.is_some (find_valid store token)

let invalidate store token =
  with_lock store (fun () ->
      let existed = Hashtbl.mem store.entries token in
      Hashtbl.remove store.entries token;
      existed)
