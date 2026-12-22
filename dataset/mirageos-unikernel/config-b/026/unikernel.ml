open Lwt.Infix

type measure = M | Cm | Km | G | Kg | Celsius | Fahrenheit

type dimension = Length | Mass | Temperature

type session = {
  mutable source : measure;
  mutable destination : measure;
}

let parse_unit = function
  | "m" -> Some M
  | "cm" -> Some Cm
  | "km" -> Some Km
  | "g" -> Some G
  | "kg" -> Some Kg
  | "C" -> Some Celsius
  | "F" -> Some Fahrenheit
  | _ -> None

let unit_name = function
  | M -> "m"
  | Cm -> "cm"
  | Km -> "km"
  | G -> "g"
  | Kg -> "kg"
  | Celsius -> "C"
  | Fahrenheit -> "F"

let dimension = function
  | M | Cm | Km -> Length
  | G | Kg -> Mass
  | Celsius | Fahrenheit -> Temperature

let scale = function
  | M | G -> 1.
  | Cm -> 0.01
  | Km | Kg -> 1000.
  | Celsius | Fahrenheit -> invalid_arg "scale: temperature"

let convert source destination value =
  if source = destination then value
  else
    match source, destination with
    | Celsius, Fahrenheit -> value *. 1.8 +. 32.
    | Fahrenheit, Celsius -> (value -. 32.) /. 1.8
    | _ -> value *. (scale source /. scale destination)

(* Grammatica decimale: segno opzionale, mantissa con almeno una cifra,
   esponente decimale opzionale. Non accetta NaN, infinito, esadecimali
   o separatori diversi dal punto. *)
let parse_number text =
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
    while !position < length &&
          text.[!position] >= '0' && text.[!position] <= '9' do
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
    if !position < length &&
       (text.[!position] = 'e' || text.[!position] = 'E') then begin
      incr position;
      skip_sign ();
      digits () > 0
    end else true
  in
  if before + after = 0 || not exponent_valid || !position <> length then
    None
  else
    match float_of_string_opt text with
    | Some value ->
        (match classify_float value with
         | FP_nan | FP_infinite -> None
         | FP_normal | FP_subnormal | FP_zero -> Some value)
    | None -> None

let words line =
  String.split_on_char ' ' (String.map (function '\t' -> ' ' | c -> c) line)
  |> List.filter (fun word -> word <> "")

let remove_final_cr line =
  let length = String.length line in
  if length > 0 && line.[length - 1] = '\r' then
    String.sub line 0 (length - 1)
  else line

(* Il booleano indica se chiudere dopo aver inviato la risposta. *)
let execute session line =
  match words (remove_final_cr line) with
  | [ "UNITS"; source; destination ] ->
      (match parse_unit source, parse_unit destination with
       | Some source, Some destination
         when dimension source = dimension destination ->
           session.source <- source;
           session.destination <- destination;
           "OK", false
       | _ -> "ERROR unità", false)
  | [ "CONVERT"; text ] ->
      (match parse_number text with
       | None -> "ERROR valore", false
       | Some value ->
           let result = convert session.source session.destination value in
           Printf.sprintf "VALUE %.6f %s" result
             (unit_name session.destination), false)
  | [ "SHOW" ] ->
      Printf.sprintf "UNITS %s %s"
        (unit_name session.source) (unit_name session.destination), false
  | [ "QUIT" ] -> "BYE", true
  | _ -> "ERROR comando", false

module Main (Stack : Mirage_stack.V4V6) = struct
  let serve flow =
    (* Nessuno stato mutabile è condiviso fra connessioni. *)
    let session = { source = M; destination = Cm } in
    let pending = Buffer.create 256 in
    let respond line =
      let response, quit = execute session line in
      Stack.TCP.write flow (Cstruct.of_string (response ^ "\n"))
      >|= function
      | Error _ -> false
      | Ok () -> not quit
    in
    let rec consume chunk offset =
      match String.index_from_opt chunk offset '\n' with
      | None ->
          Buffer.add_substring pending chunk offset
            (String.length chunk - offset);
          Lwt.return_true
      | Some newline ->
          Buffer.add_substring pending chunk offset (newline - offset);
          let line = Buffer.contents pending in
          Buffer.clear pending;
          respond line >>= fun continue ->
          if continue then consume chunk (newline + 1)
          else Lwt.return_false
    in
    let rec read_loop () =
      Stack.TCP.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume (Cstruct.to_string data) 0 >>= fun continue ->
          if continue then read_loop () else Lwt.return_unit
    in
    Lwt.finalize
      (fun () -> Lwt.catch read_loop (fun _ -> Lwt.return_unit))
      (fun () ->
        Lwt.catch
          (fun () -> Stack.TCP.close flow)
          (fun _ -> Lwt.return_unit))

  let start stack =
    Stack.TCP.listen (Stack.tcp stack) ~port:7001 serve;
    Stack.listen stack
end
