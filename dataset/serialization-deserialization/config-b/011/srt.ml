type subtitle = {
  start_ms : int;
  end_ms : int;
  text : string list;
}

type error = {
  line : int;
  message : string;
}

let is_digit c = c >= '0' && c <= '9'

let digits s =
  String.length s > 0 && String.for_all is_digit s

let parse_timestamp s =
  let len = String.length s in
  (* Hours have at least two digits; the remaining suffix has fixed width. *)
  let hlen = len - 10 in
  if hlen < 2 || s.[hlen] <> ':' || s.[hlen + 3] <> ':'
     || s.[hlen + 6] <> ',' then None
  else
    let hours = String.sub s 0 hlen in
    let minutes = String.sub s (hlen + 1) 2 in
    let seconds = String.sub s (hlen + 4) 2 in
    let millis = String.sub s (hlen + 7) 3 in
    if not (digits hours && digits minutes && digits seconds && digits millis)
    then None
    else
      match int_of_string_opt hours, int_of_string_opt minutes,
            int_of_string_opt seconds, int_of_string_opt millis with
      | Some h, Some m, Some sec, Some ms when m < 60 && sec < 60 ->
          let remainder = (m * 60 + sec) * 1000 + ms in
          if h > (max_int - remainder) / 3_600_000 then None
          else Some (h * 3_600_000 + remainder)
      | _ -> None

let parse_timing s =
  match String.split_on_char ' ' s with
  | [start; "-->"; finish] ->
      (match parse_timestamp start, parse_timestamp finish with
       | Some a, Some b -> Some (a, b)
       | _ -> None)
  | _ -> None

let decode input =
  let raw_lines = String.split_on_char '\n' input in
  (* A final LF terminates the preceding line rather than adding a new one. *)
  let raw_lines =
    if String.length input > 0 && input.[String.length input - 1] = '\n'
    then List.rev (List.tl (List.rev raw_lines))
    else if input = "" then [] else raw_lines
  in
  let normalize line =
    let n = String.length line in
    if n > 0 && line.[n - 1] = '\r' then String.sub line 0 (n - 1)
    else line
  in
  let lines = Array.of_list (List.map normalize raw_lines) in
  let count = Array.length lines in
  let fail line message = Error { line; message } in
  let rec blocks i acc =
    if i = count then Ok (List.rev acc)
    else if lines.(i) = "" then fail (i + 1) "Unexpected empty line"
    else if not (digits lines.(i)) then fail (i + 1) "Expected a numeric index"
    else if i + 1 >= count then fail (i + 2) "Expected a timing line"
    else
      match parse_timing lines.(i + 1) with
      | None -> fail (i + 2) "Invalid timing line"
      | Some (start_ms, end_ms) when end_ms < start_ms ->
          fail (i + 2) "End precedes start"
      | Some (start_ms, end_ms) ->
          let first = i + 2 in
          if first >= count || lines.(first) = "" then
            fail (first + 1) "Expected at least one text line"
          else
            let rec gather j text =
              if j = count || lines.(j) = "" then (j, List.rev text)
              else gather (j + 1) (lines.(j) :: text)
            in
            let next, text = gather first [] in
            let subtitle = { start_ms; end_ms; text } in
            if next = count then Ok (List.rev (subtitle :: acc))
            else blocks (next + 1) (subtitle :: acc)
  in
  blocks 0 []

let shift delta subtitles =
  let add_saturating value =
    if delta > 0 && value > max_int - delta then max_int
    else if delta < 0 && value < min_int - delta then min_int
    else value + delta
  in
  List.filter_map
    (fun subtitle ->
      let finish = add_saturating subtitle.end_ms in
      if finish < 0 then None
      else
        let start = max 0 (add_saturating subtitle.start_ms) in
        Some { subtitle with start_ms = start; end_ms = finish })
    subtitles

let format_timestamp ms =
  let hours = ms / 3_600_000 in
  let minutes = (ms / 60_000) mod 60 in
  let seconds = (ms / 1000) mod 60 in
  let millis = ms mod 1000 in
  Printf.sprintf "%02d:%02d:%02d,%03d" hours minutes seconds millis

let encode subtitles =
  let buffer = Buffer.create 256 in
  List.iteri
    (fun index subtitle ->
      if subtitle.start_ms < 0 || subtitle.end_ms < subtitle.start_ms then
        invalid_arg "Srt.encode: invalid interval";
      if subtitle.text = [] ||
         List.exists
           (fun line -> line = "" || String.contains line '\n' || String.contains line '\r')
           subtitle.text
      then invalid_arg "Srt.encode: invalid text";
      if index > 0 then Buffer.add_char buffer '\n';
      Printf.bprintf buffer "%d\n%s --> %s\n" (index + 1)
        (format_timestamp subtitle.start_ms) (format_timestamp subtitle.end_ms);
      List.iter (fun line -> Buffer.add_string buffer line; Buffer.add_char buffer '\n') subtitle.text)
    subtitles;
  Buffer.contents buffer
