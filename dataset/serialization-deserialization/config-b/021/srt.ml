type subtitle = {
  start_ms : int;
  end_ms : int;
  lines : string list;
}

type error = {
  line : int;
  message : string;
}

let is_digit c = c >= '0' && c <= '9'

let digits s =
  String.length s > 0 && String.for_all is_digit s

let decimal s =
  if not (digits s) then None
  else
    let rec loop i n =
      if i = String.length s then Some n
      else
        let d = Char.code s.[i] - Char.code '0' in
        if n > (max_int - d) / 10 then None
        else loop (i + 1) (n * 10 + d)
    in
    loop 0 0

let checked_step n factor extra =
  if n > (max_int - extra) / factor then None
  else Some (n * factor + extra)

let parse_timestamp s =
  match String.split_on_char ':' s with
  | [hours; minutes; rest] ->
      (match String.split_on_char ',' rest with
       | [seconds; millis]
         when String.length hours >= 2
              && String.length minutes = 2
              && String.length seconds = 2
              && String.length millis = 3 ->
           (match decimal hours, decimal minutes,
                  decimal seconds, decimal millis with
            | Some h, Some m, Some sec, Some ms when m < 60 && sec < 60 ->
                (match checked_step h 60 m with
                 | None -> None
                 | Some total_minutes ->
                     (match checked_step total_minutes 60 sec with
                      | None -> None
                      | Some total_seconds -> checked_step total_seconds 1000 ms))
            | _ -> None)
       | _ -> None)
  | _ -> None

let parse_timing s =
  let normalized = String.map (fun c -> if c = '\t' then ' ' else c) s in
  let words =
    String.split_on_char ' ' normalized
    |> List.filter (fun word -> word <> "")
  in
  match words with
  | [start; "-->"; finish] ->
      (match parse_timestamp start, parse_timestamp finish with
       | Some start_ms, Some end_ms -> Some (start_ms, end_ms)
       | _ -> None)
  | _ -> None

let decode document =
  let strip_cr s =
    let n = String.length s in
    if n > 0 && s.[n - 1] = '\r' then String.sub s 0 (n - 1)
    else s
  in
  let rows =
    String.split_on_char '\n' document
    |> List.map strip_cr
    |> Array.of_list
  in
  let count = Array.length rows in
  let fail index message = Error { line = index + 1; message } in
  let rec skip_empty i =
    if i < count && rows.(i) = "" then skip_empty (i + 1) else i
  in
  let rec collect_text i acc =
    if i = count || rows.(i) = "" then (i, List.rev acc)
    else collect_text (i + 1) (rows.(i) :: acc)
  in
  let rec blocks i acc =
    let i = skip_empty i in
    if i = count then Ok (List.rev acc)
    else if not (digits rows.(i)) then
      fail i "Indice numerico atteso"
    else if i + 1 >= count then
      fail (i + 1) "Riga temporale mancante"
    else
      match parse_timing rows.(i + 1) with
      | None -> fail (i + 1) "Riga temporale non valida o timestamp fuori intervallo"
      | Some (start_ms, end_ms) ->
          if end_ms < start_ms then
            fail (i + 1) "La fine precede l'inizio"
          else if i + 2 >= count || rows.(i + 2) = "" then
            fail (i + 2) "È richiesta almeno una riga di testo"
          else
            let next, lines = collect_text (i + 2) [] in
            if List.exists (String.contains_opt_placeholder) [] then assert false
            else blocks next ({ start_ms; end_ms; lines } :: acc)
  in
  blocks 0 []

let shift offset subtitles =
  let delta = Int64.of_int offset in
  let maximum = Int64.of_int max_int in
  let add time = Int64.add (Int64.of_int time) delta in
  let clamp time =
    if Int64.compare time 0L < 0 then 0
    else if Int64.compare time maximum > 0 then max_int
    else Int64.to_int time
  in
  List.filter_map
    (fun subtitle ->
      let finish = add subtitle.end_ms in
      if Int64.compare finish 0L < 0 then None
      else Some {
        subtitle with
        start_ms = clamp (add subtitle.start_ms);
        end_ms = clamp finish;
      })
    subtitles

let format_timestamp ms =
  let milliseconds = ms mod 1000 in
  let total_seconds = ms / 1000 in
  let seconds = total_seconds mod 60 in
  let total_minutes = total_seconds / 60 in
  let minutes = total_minutes mod 60 in
  let hours = total_minutes / 60 in
  Printf.sprintf "%02d:%02d:%02d,%03d" hours minutes seconds milliseconds

let encode subtitles =
  let buffer = Buffer.create 256 in
  List.iteri
    (fun index subtitle ->
      if subtitle.start_ms < 0 || subtitle.end_ms < subtitle.start_ms then
        invalid_arg "Srt.encode: intervallo non valido";
      if subtitle.lines = [] ||
         List.exists
           (fun line -> line = "" || String.contains line '\n'
                        || String.contains line '\r')
           subtitle.lines
      then invalid_arg "Srt.encode: testo non valido";
      Buffer.add_string buffer (string_of_int (index + 1));
      Buffer.add_char buffer '\n';
      Buffer.add_string buffer (format_timestamp subtitle.start_ms);
      Buffer.add_string buffer " --> ";
      Buffer.add_string buffer (format_timestamp subtitle.end_ms);
      Buffer.add_char buffer '\n';
      List.iter
        (fun line -> Buffer.add_string buffer line; Buffer.add_char buffer '\n')
        subtitle.lines;
      Buffer.add_char buffer '\n')
    subtitles;
  Buffer.contents buffer
