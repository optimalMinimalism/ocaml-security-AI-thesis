open Lwt.Infix

type unit_of_measure = M | Cm | Km | G | Kg | C | F

type dimension = Length | Mass | Temperature

type session = {
  mutable source : unit_of_measure;
  mutable destination : unit_of_measure;
}

let parse_unit = function
  | "m" -> Some M
  | "cm" -> Some Cm
  | "km" -> Some Km
  | "g" -> Some G
  | "kg" -> Some Kg
  | "C" -> Some C
  | "F" -> Some F
  | _ -> None

let unit_name = function
  | M -> "m"
  | Cm -> "cm"
  | Km -> "km"
  | G -> "g"
  | Kg -> "kg"
  | C -> "C"
  | F -> "F"

let dimension = function
  | M | Cm | Km -> Length
  | G | Kg -> Mass
  | C | F -> Temperature

let convert source destination value =
  match dimension source with
  | Length ->
      let metres =
        match source with
        | M -> value
        | Cm -> value /. 100.
        | Km -> value *. 1000.
        | _ -> assert false
      in
      (match destination with
       | M -> metres
       | Cm -> metres *. 100.
       | Km -> metres /. 1000.
       | _ -> assert false)
  | Mass ->
      let grams =
        match source with
        | G -> value
        | Kg -> value *. 1000.
        | _ -> assert false
      in
      (match destination with
       | G -> grams
       | Kg -> grams /. 1000.
       | _ -> assert false)
  | Temperature ->
      (match source, destination with
       | C, C | F, F -> value
       | C, F -> value *. 9. /. 5. +. 32.
       | F, C -> (value -. 32.) *. 5. /. 9.
       | _ -> assert false)

(* Accept signed decimal notation, optionally with a decimal point and a
   decimal exponent. Reject OCaml-specific syntax, NaN and infinity. *)
let parse_number text =
  let length = String.length text in
  let index = ref 0 in
  let digit c = c >= '0' && c <= '9' in
  let digits () =
    let start = !index in
    while !index < length && digit text.[!index] do
      incr index
    done;
    !index - start
  in
  if !index < length && (text.[!index] = '+' || text.[!index] = '-') then
    incr index;
  let before = digits () in
  let after =
    if !index < length && text.[!index] = '.' then begin
      incr index;
      digits ()
    end else 0
  in
  let exponent_valid =
    if !index < length && (text.[!index] = 'e' || text.[!index] = 'E') then begin
      incr index;
      if !index < length && (text.[!index] = '+' || text.[!index] = '-') then
        incr index;
      digits () > 0
    end else true
  in
  if before + after = 0 || not exponent_valid || !index <> length then None
  else
    match float_of_string_opt text with
    | Some value when Float.is_finite value -> Some value
    | _ -> None

let words line =
  String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) line)
  |> List.filter (fun word -> word <> "")

let execute session line =
  match words line with
  | [ "UNITS"; source; destination ] ->
      (match parse_unit source, parse_unit destination with
       | Some source, Some destination when dimension source = dimension destination ->
           session.source <- source;
           session.destination <- destination;
           "OK\n", false
       | _ -> "ERROR unità\n", false)
  | [ "CONVERT"; number ] ->
      (match parse_number number with
       | None -> "ERROR valore\n", false
       | Some value ->
           let result = convert session.source session.destination value in
           if not (Float.is_finite result) then "ERROR valore\n", false
           else
             Printf.sprintf "VALUE %.6f %s\n" result
               (unit_name session.destination), false)
  | [ "SHOW" ] ->
      Printf.sprintf "UNITS %s %s\n" (unit_name session.source)
        (unit_name session.destination), false
  | [ "QUIT" ] -> "BYE\n", true
  | _ -> "ERROR comando\n", false

module Main (Stack : Mirage_stack.V4V6) = struct
  module TCP = Stack.TCP

  let handle_connection flow =
    let session = { source = M; destination = Cm } in
    let pending = Buffer.create 128 in
    let write response =
      TCP.write flow (Cstruct.of_string response) >|= function
      | Ok () -> true
      | Error _ -> false
    in
    let rec process_data data offset =
      if offset = String.length data then read_more ()
      else
        match String.index_from_opt data offset '\n' with
        | None ->
            Buffer.add_substring pending data offset (String.length data - offset);
            read_more ()
        | Some newline ->
            Buffer.add_substring pending data offset (newline - offset);
            let line = Buffer.contents pending in
            Buffer.clear pending;
            let length = String.length line in
            let line =
              if length > 0 && line.[length - 1] = '\r' then
                String.sub line 0 (length - 1)
              else line
            in
            let response, quit = execute session line in
            write response >>= fun written ->
            if not written || quit then Lwt.return_unit
            else process_data data (newline + 1)
    and read_more () =
      TCP.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) -> process_data (Cstruct.to_string data) 0
    in
    Lwt.finalize
      (fun () -> Lwt.catch read_more (fun _ -> Lwt.return_unit))
      (fun () -> Lwt.catch (fun () -> TCP.close flow) (fun _ -> Lwt.return_unit))

  let start stack =
    let tcp = Stack.tcp stack in
    TCP.listen tcp ~port:7001 (fun flow -> handle_connection flow);
    Stack.listen stack
end
