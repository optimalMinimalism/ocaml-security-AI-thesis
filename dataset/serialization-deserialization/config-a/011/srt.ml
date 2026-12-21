type subtitle = { start_ms : int; end_ms : int; text : string list }
type error = { line : int; message : string }

let decode input =
  let lines = String.split_on_char '\n' input |> List.map (fun s ->
    let n = String.length s in
    if n >  0 && s.[n - 1] = '\r' then String.sub s 0 (n - 1) else s)
    |> Array.of_list in
  let count = Array.length lines in
  let fail line message = Error { line; message } in
  let digits s =
    String.length s > 0 &&
    let rec loop i = i = String.length s ||
      (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1)) in
    loop 0 in
  let timestamp s =
    if String.length s <> 12 || s.[2] <> ':' || s.[5] <> ':' || s.[8] <> ',' then None
    else
      let part pos len = String.sub s pos len in
      let h = part 0 2 and m = part 3 2 and sec = part 6 2 and ms = part 9 3 in
      if not (List.for_all digits [h; m; sec; ms]) then None
      else
        let h = int_of_string h and m = int_of_string m and sec = int_of_string sec and ms = int_of_string ms in
        if m > 59 || sec > 59 then None
        else Some (((h * 60 + m) * 60 + sec) * 1000 + ms) in
  let timing s =
    if String.length s <> 29 || String.sub s 12 5 <> " --> " then None
    else match timestamp (String.sub s 0 12), timestamp (String.sub s 17 12) with
      | Some a, Some b -> Some (a, b)
      | _ -> None in
  let rec blocks i acc =
    if i >= count || (i = count - 1 && lines.(i) = "") then Ok (List.rev acc)
    else if not (digits lines.(i)) then fail (i + 1) "Indice numerico atteso"
    else if i + 1 >= count then fail (i + 2) "Riga temporale mancante"
    else match timing lines.(i + 1) with
      | None -> fail (i + 2) "Riga temporale non valida"
      | Some (a, b) when b < a -> fail (i + 2) "La fine precede l'inizio"
      | Some (a, b) ->
        let rec collect j acc_text =
          if j >= count || lines.(j) = "" then (j, List.rev acc_text)
          else collect (j + 1) (lines.(j) :: acc_text) in
        let j, text = collect (i + 2) [] in
        if text = [] then fail (i + 3) "Testo del sottotitolo mancante"
        else blocks (if j < count then j + 1 else j) ({ start_ms = a; end_ms = b; text } :: acc)
  in
  blocks 0 []

let shift delta subtitles =
  let add t =
    if delta >= 0 then if t > max_int - delta then max_int else t + delta
    else if t < -(delta + 1) then -1 else if t = -(delta + 1) then -1 else t + delta in
  List.filter_map (fun subtitle ->
    let finish = add subtitle.end_ms in
    if finish < 0 then None
    else Some { subtitle with start_ms = max 0 (add subtitle.start_ms); end_ms = finish }) subtitles

let encode subtitles =
  let buffer = Buffer.create 256 in
  let timestamp ms =
    let hours = ms / 3_600_000 in
    let minutes = (ms / 60_000) mod 60 in
    let seconds = (ms / 1_000) mod 60 in
    Printf.sprintf "%02d:%02d:%02d,%03d" hours minutes seconds (ms mod 1_000) in
  List.iteri (fun i subtitle ->
    if subtitle.start_ms < 0 || subtitle.end_ms < subtitle.start_ms ||
       subtitle.end_ms >= 360_000_000 || subtitle.text = [] ||
       List.exists (fun line -> line = "" || String.contains line '\n' || String.contains line '\r') subtitle.text
    then invalid_arg "Srt.encode: invalid subtitle";
    if i > 0 then Buffer.add_char buffer '\n';
    Printf.bprintf buffer "%d\n%s --> %s\n" (i + 1) (timestamp subtitle.start_ms) (timestamp subtitle.end_ms);
    List.iter (fun line -> Buffer.add_string buffer line; Buffer.add_char buffer '\n') subtitle.text
  ) subtitles;
  Buffer.contents buffer
