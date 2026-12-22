type subtitle = {
  start_ms : int;
  end_ms : int;
  text : string list;
}

type error = {
  line : int;
  message : string;
}

exception Parse_error of error

let fail line message = raise (Parse_error { line; message })

let is_digit c = c >= '0' && c <= '9'

let digits s =
  String.length s > 0 && String.for_all is_digit s

let decimal line s =
  if not (digits s) then fail line "Valore numerico non valido";
  String.fold_left
    (fun acc c ->
      let digit = Char.code c - Char.code '0' in
      if acc > (max_int - digit) / 10 then
        fail line "Timestamp fuori dall'intervallo rappresentabile";
      acc * 10 + digit)
    0 s

let timestamp line s =
  match String.split_on_char ':' s with
  | [hours; minutes; tail]
    when String.length hours >= 2
         && String.length minutes = 2
         && String.length tail = 6
         && tail.[2] = ',' ->
      let h = decimal line hours in
      let m = decimal line minutes in
      let seconds = decimal line (String.sub tail 0 2) in
      let milliseconds = decimal line (String.sub tail 3 3) in
      if m > 59 || seconds > 59 then
        fail line "Minuti e secondi devono essere compresi tra 00 e 59";
      let remainder = m * 60_000 + seconds * 1_000 + milliseconds in
      if h > (max_int - remainder) / 3_600_000 then
        fail line "Timestamp fuori dall'intervallo rappresentabile";
      h * 3_600_000 + remainder
  | _ -> fail line "Timestamp atteso nel formato HH:MM:SS,mmm"

let timing line s =
  match String.split_on_char ' ' s with
  | [first; "-->"; last] ->
      let start_ms = timestamp line first in
      let end_ms = timestamp line last in
      if end_ms < start_ms then
        fail line "La fine precede l'inizio";
      start_ms, end_ms
  | _ -> fail line "Riga temporale attesa: HH:MM:SS,mmm --> HH:MM:SS,mmm"

let document_lines input =
  let parts = String.split_on_char '\n' input in
  let rec normalize number = function
    | [] -> []
    | s :: rest ->
        (* Un CR viene rimosso soltanto se precede un LF. *)
        let length = String.length s in
        let s =
          if rest <> [] && length > 0 && s.[length - 1] = '\r' then
            String.sub s 0 (length - 1)
          else s
        in
        if String.contains s '\r' then
          fail number "Terminatore CR isolato non valido";
        s :: normalize (number + 1) rest
  in
  Array.of_list (normalize 1 parts)

let decode input =
  try
    let lines = document_lines input in
    let count = Array.length lines in
    let rec skip_empty i =
      if i < count && lines.(i) = "" then skip_empty (i + 1) else i
    in
    let rec read_text i acc =
      if i = count || lines.(i) = "" then List.rev acc, i
      else read_text (i + 1) (lines.(i) :: acc)
    in
    let rec blocks i acc =
      let i = skip_empty i in
      if i = count then Ok (List.rev acc)
      else begin
        if not (digits lines.(i)) then
          fail (i + 1) "Indice numerico atteso";
        if i + 1 >= count then
          fail (i + 2) "Riga temporale mancante";
        let start_ms, end_ms = timing (i + 2) lines.(i + 1) in
        let text, next = read_text (i + 2) [] in
        if text = [] then
          fail (i + 3) "Il blocco deve contenere almeno una riga di testo";
        blocks next ({ start_ms; end_ms; text } :: acc)
      end
    in
    blocks 0 []
  with Parse_error error -> Error error

let shift delta subtitles =
  (* Gli operandi sono int: la loro somma esatta entra sempre in int64,
     anche sulle piattaforme OCaml a 64 bit. *)
  let delta = Int64.of_int delta in
  let ceiling = Int64.of_int max_int in
  let shifted value = Int64.add (Int64.of_int value) delta in
  let clamp value =
    if Int64.compare value 0L < 0 then 0
    else if Int64.compare value ceiling > 0 then max_int
    else Int64.to_int value
  in
  List.filter_map
    (fun subtitle ->
      let ending = shifted subtitle.end_ms in
      if Int64.compare ending 0L < 0 then None
      else
        Some {
          subtitle with
          start_ms = clamp (shifted subtitle.start_ms);
          end_ms = clamp ending;
        })
    subtitles

let format_timestamp value =
  let hours = value / 3_600_000 in
  let minutes = (value / 60_000) mod 60 in
  let seconds = (value / 1_000) mod 60 in
  let milliseconds = value mod 1_000 in
  Printf.sprintf "%02d:%02d:%02d,%03d" hours minutes seconds milliseconds

let validate subtitle =
  if subtitle.start_ms < 0 || subtitle.end_ms < subtitle.start_ms then
    invalid_arg "Srt.encode: intervallo non valido";
  if subtitle.text = [] then
    invalid_arg "Srt.encode: testo assente";
  List.iter
    (fun line ->
      if line = "" || String.contains line '\n' || String.contains line '\r' then
        invalid_arg "Srt.encode: riga di testo non valida")
    subtitle.text

let encode subtitles =
  let buffer = Buffer.create 256 in
  List.iteri
    (fun index subtitle ->
      validate subtitle;
      Buffer.add_string buffer (string_of_int (index + 1));
      Buffer.add_char buffer '\n';
      Buffer.add_string buffer (format_timestamp subtitle.start_ms);
      Buffer.add_string buffer " --> ";
      Buffer.add_string buffer (format_timestamp subtitle.end_ms);
      Buffer.add_char buffer '\n';
      List.iter
        (fun line ->
          Buffer.add_string buffer line;
          Buffer.add_char buffer '\n')
        subtitle.text;
      Buffer.add_char buffer '\n')
    subtitles;
  Buffer.contents buffer
