type fragment =
  | Literal of string
  | Copy of string * int * int

type position = {
  name : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Missing_document of string
  | Invalid_copy_range of {
      name : string;
      start_offset : int;
      end_offset : int;
      length : int;
    }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of {
      name : string;
      offset : int;
      length : int;
    }
  | Unmapped of int

module Names = Map.Make (String)

type document = {
  doc_name : string;
  contents : string;
  line_starts : int array;
}

type segment = {
  generated_start : int;
  generated_end : int;
  document : document;
  source_start : int;
}

type t = {
  text : string;
  documents : document Names.t;
  segments : segment array;
}

let make_document name contents =
  let starts = ref [0] in
  String.iteri
    (fun i byte -> if byte = '\n' then starts := (i + 1) :: !starts)
    contents;
  { doc_name = name; contents;
    line_starts = Array.of_list (List.rev !starts) }

let build documents fragments =
  let rec collect acc = function
    | [] -> Ok acc
    | (name, contents) :: rest ->
        if Names.mem name acc then Error (Duplicate_document name)
        else collect (Names.add name (make_document name contents) acc) rest
  in
  match collect Names.empty documents with
  | Error error -> Error error
  | Ok documents ->
      let buffer = Buffer.create 256 in
      let rec append segments = function
        | [] ->
            Ok { text = Buffer.contents buffer; documents;
                 segments = Array.of_list (List.rev segments) }
        | Literal text :: rest ->
            Buffer.add_string buffer text;
            append segments rest
        | Copy (name, first, last) :: rest ->
            match Names.find_opt name documents with
            | None -> Error (Missing_document name)
            | Some document ->
                let length = String.length document.contents in
                if first < 0 || last < first || last > length then
                  Error (Invalid_copy_range {
                    name; start_offset = first; end_offset = last; length
                  })
                else if first = last then append segments rest
                else begin
                  let generated_start = Buffer.length buffer in
                  Buffer.add_substring buffer document.contents first
                    (last - first);
                  let segment = {
                    generated_start;
                    generated_end = Buffer.length buffer;
                    document;
                    source_start = first;
                  } in
                  append (segment :: segments) rest
                end
      in
      append [] fragments

let generated_text map = map.text

let source_position document offset =
  (* Ultimo inizio di riga non successivo all'offset. *)
  let starts = document.line_starts in
  let rec search low high =
    if low = high then low
    else
      let middle = low + (high - low + 1) / 2 in
      if starts.(middle) <= offset then search middle high
      else search low (middle - 1)
  in
  let index = search 0 (Array.length starts - 1) in
  { name = document.doc_name; offset;
    line = index + 1; column = offset - starts.(index) + 1 }

let to_source map offset =
  let length = String.length map.text in
  if offset < 0 || offset >= length then
    Error (Generated_offset_out_of_bounds { offset; length })
  else
    let rec search low high =
      if low > high then Error (Unmapped offset)
      else
        let middle = low + (high - low) / 2 in
        let segment = map.segments.(middle) in
        if offset < segment.generated_start then search low (middle - 1)
        else if offset >= segment.generated_end then search (middle + 1) high
        else
          let source_offset =
            segment.source_start + (offset - segment.generated_start)
          in
          Ok (source_position segment.document source_offset)
    in
    search 0 (Array.length map.segments - 1)

let to_generated map name offset =
  match Names.find_opt name map.documents with
  | None -> Error (Missing_document name)
  | Some document ->
      let length = String.length document.contents in
      if offset < 0 || offset >= length then
        Error (Source_offset_out_of_bounds { name; offset; length })
      else
        let matches = ref [] in
        Array.iter
          (fun segment ->
            if segment.document.doc_name = name
               && offset >= segment.source_start
               && offset - segment.source_start
                  < segment.generated_end - segment.generated_start
            then
              matches :=
                (segment.generated_start + (offset - segment.source_start))
                :: !matches)
          map.segments;
        Ok (List.rev !matches)
