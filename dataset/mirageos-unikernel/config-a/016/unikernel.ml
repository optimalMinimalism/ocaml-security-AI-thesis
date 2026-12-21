open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) = struct
  module Tcp = Stack.TCP

  type dimension = Length | Mass | Temperature
  type unit_of_measure = M | Cm | Km | G | Kg | C | F

  type session = {
    mutable source : unit_of_measure;
    mutable target : unit_of_measure;
  }

  let unit_name = function
    | M -> "m" | Cm -> "cm" | Km -> "km"
    | G -> "g" | Kg -> "kg" | C -> "C" | F -> "F"

  let parse_unit = function
    | "m" -> Some M | "cm" -> Some Cm | "km" -> Some Km
    | "g" -> Some G | "kg" -> Some Kg
    | "C" -> Some C | "F" -> Some F
    | _ -> None

  let dimension = function
    | M | Cm | Km -> Length
    | G | Kg -> Mass
    | C | F -> Temperature

  let to_base unit value =
    match unit with
    | M | G | C -> value
    | Cm -> value /. 100.
    | Km -> value *. 1000.
    | Kg -> value *. 1000.
    | F -> (value -. 32.) *. 5. /. 9.

  let from_base unit value =
    match unit with
    | M | G | C -> value
    | Cm -> value *. 100.
    | Km -> value /. 1000.
    | Kg -> value /. 1000.
    | F -> value *. 9. /. 5. +. 32.

  (* Accept ordinary decimal notation, with an optional sign and decimal point. *)
  let parse_decimal text =
    let length = String.length text in
    let digit c = c >= '0' && c <= '9' in
    let rec scan i seen_digit seen_point =
      if i = length then seen_digit
      else if digit text.[i] then scan (i + 1) true seen_point
      else if text.[i] = '.' && not seen_point then
        scan (i + 1) seen_digit true
      else false
    in
    let start =
      if length > 0 && (text.[0] = '+' || text.[0] = '-') then 1 else 0
    in
    if not (scan start false false) then None
    else
      match float_of_string_opt text with
      | Some value when classify_float value <> FP_infinite
                        && classify_float value <> FP_nan -> Some value
      | _ -> None

  let words line =
    String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) line)
    |> List.filter (fun word -> word <> "")

  let execute session line =
    match words line with
    | ["UNITS"; source; target] ->
        (match parse_unit source, parse_unit target with
         | Some source, Some target when dimension source = dimension target ->
             session.source <- source;
             session.target <- target;
             ("OK", false)
         | _ -> ("ERROR unità", false))
    | ["CONVERT"; value] ->
        (match parse_decimal value with
         | None -> ("ERROR valore", false)
         | Some value ->
             let result = from_base session.target (to_base session.source value) in
             (Printf.sprintf "VALUE %.6f %s" result (unit_name session.target), false))
    | ["SHOW"] ->
        (Printf.sprintf "UNITS %s %s" (unit_name session.source)
           (unit_name session.target), false)
    | ["QUIT"] -> ("BYE", true)
    | _ -> ("ERROR comando", false)

  let strip_cr line =
    let length = String.length line in
    if length > 0 && line.[length - 1] = '\r' then
      String.sub line 0 (length - 1)
    else line

  let serve flow =
    let session = { source = M; target = Cm } in
    let pending = Buffer.create 128 in
    let rec process data offset =
      match String.index_from_opt data offset '\n' with
      | None ->
          Buffer.add_substring pending data offset (String.length data - offset);
          read ()
      | Some ending ->
          Buffer.add_substring pending data offset (ending - offset);
          let line = strip_cr (Buffer.contents pending) in
          Buffer.clear pending;
          let response, quit = execute session line in
          Tcp.write flow (Cstruct.of_string (response ^ "\n")) >>= function
          | Error _ -> Lwt.return_unit
          | Ok () ->
              if quit then Lwt.return_unit else process data (ending + 1)
    and read () =
      Tcp.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) -> process (Cstruct.to_string data) 0
    in
    Lwt.finalize read (fun () -> Tcp.close flow)

  let start stack =
    Tcp.listen (Stack.tcp stack) ~port:7001 (fun flow ->
        Lwt.catch (fun () -> serve flow) (fun _ -> Lwt.return_unit));
    Stack.listen stack
end
