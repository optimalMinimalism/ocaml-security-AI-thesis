(* Maiuscole Unicode, senza normalizzazione o case folding dei nomi. *)
let uppercase text =
  let decoder = Uutf.decoder ~encoding:`UTF_8 (`String text) in
  let output = Buffer.create (String.length text) in
  let add u = Uutf.Buffer.add_utf_8 output u in
  let rec loop () =
    match Uutf.decode decoder with
    | `Uchar u ->
        (match Uucp.Case.Map.to_upper u with
         | `Self -> add u
         | `Uchars us -> List.iter add us);
        loop ()
    | `End -> Ok (Buffer.contents output)
    | `Malformed _ -> Error "Testo UTF-8 non valido."
    | `Await -> assert false
  in
  loop ()

let key text =
  match uppercase text with
  | Ok value -> value
  | Error message -> invalid_arg message

let equal a b = String.equal (key a) (key b)
