open Lwt.Infix

type dimension = Length | Mass | Temperature

type measure = M | Cm | Km | G | Kg | C | F

type session = { source : measure; destination : measure }

let initial_session = { source = M; destination = Cm }

let measure_of_string = function
  | "m" -> Some M
  | "cm" -> Some Cm
  | "km" -> Some Km
  | "g" -> Some G
  | "kg" -> Some Kg
  | "C" -> Some C
  | "F" -> Some F
  | _ -> None

let name = function
  | M -> "m" | Cm -> "cm" | Km -> "km"
  | G -> "g" | Kg -> "kg" | C -> "C" | F -> "F"

let dimension = function
  | M | Cm | Km -> Length
  | G | Kg -> Mass
  | C | F -> Temperature

let finite value =
  match classify_float value with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

(* Sintassi decimale: segno opzionale, almeno una cifra complessiva,
   punto opzionale ed esponente decimale opzionale. *)
let decimal text =
  let length = String.length text in
  let position = ref 0 in
  let skip_sign () =
    if !position < length then
      match text.[!position] with
      | '+' | '-' -> incr position
      | _ -> ()
  in
  let digits () =
    let beginning = !position in
    while !position < length
          && text.[!position] >= '0' && text.[!position] <= '9' do
      incr position
    done;
    !position - beginning
  in
  skip_sign ();
  let before = digits () in
  let after =
    if !position < length && text.[!position] = '.' then begin
      incr position;
      digits ()
    end else 0
  in
  let exponent_valid =
    if !position < length
       && (text.[!position] = 'e' || text.[!position] = 'E') then begin
      incr position;
      skip_sign ();
      digits () > 0
    end else true
  in
  if before + after = 0 || not exponent_valid || !position <> length then
    None
  else
    match float_of_string_opt text with
    | Some value when finite value -> Some value
    | _ -> None

let convert source destination value =
  if source = destination then value
  else
    match source, destination with
    | C, F -> value *. (9. /. 5.) +. 32.
    | F, C -> (value -. 32.) *. (5. /. 9.)
    | _ ->
        let scale = function
          | M -> 1. | Cm -> 0.01 | Km -> 1000.
          | G -> 1. | Kg -> 1000.
          | C | F -> 1.
        in
        value *. (scale source /. scale destination)

let words line =
  let normalized = String.map (function '\t' -> ' ' | c -> c) line in
  String.split_on_char ' ' normalized
  |> List.filter (fun word -> word <> "")

let execute session line =
  let length = String.length line in
  let line =
    if length > 0 && line.[length - 1] = '\r' then
      String.sub line 0 (length - 1)
    else line
  in
  match words line with
  | [ "UNITS"; source; destination ] ->
      begin match measure_of_string source, measure_of_string destination with
      | Some source, Some destination
        when dimension source = dimension destination ->
          ({ source; destination }, "OK", false)
      | _ -> (session, "ERROR unità", false)
      end
  | [ "CONVERT"; text ] ->
      begin match decimal text with
      | None -> (session, "ERROR valore", false)
      | Some value ->
          let result = convert session.source session.destination value in
          if finite result then
            (session,
             Printf.sprintf "VALUE %.6f %s" result (name session.destination),
             false)
          else (session, "ERROR valore", false)
      end
  | [ "SHOW" ] ->
      (session,
       Printf.sprintf "UNITS %s %s" (name session.source)
         (name session.destination),
       false)
  | [ "QUIT" ] -> (session, "BYE", true)
  | _ -> (session, "ERROR comando", false)

module Main (Stack : Mirage_stack.V4V6) = struct
  let serve flow =
    let pending = Buffer.create 128 in
    let rec read session =
      Stack.TCP.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume session (Cstruct.to_string data) 0
    and consume session chunk beginning =
      match String.index_from_opt chunk beginning '\n' with
      | None ->
          Buffer.add_substring pending chunk beginning
            (String.length chunk - beginning);
          read session
      | Some ending ->
          Buffer.add_substring pending chunk beginning (ending - beginning);
          let line = Buffer.contents pending in
          Buffer.clear pending;
          let next_session, response, quit = execute session line in
          Stack.TCP.write flow (Cstruct.of_string (response ^ "\r\n"))
          >>= function
          | Error _ -> Lwt.return_unit
          | Ok () ->
              if quit then Lwt.return_unit
              else consume next_session chunk (ending + 1)
    in
    Lwt.catch
      (fun () ->
        Lwt.finalize
          (fun () -> read initial_session)
          (fun () -> Stack.TCP.close flow))
      (function
        | Lwt.Canceled -> Lwt.fail Lwt.Canceled
        | _ -> Lwt.return_unit)

  let start stack =
    Stack.TCP.listen (Stack.tcp stack) ~port:7001 serve;
    Stack.listen stack
end
