type document = { name : string; content : string }

type fragment =
  | Literal of string
  | Copy of string * int * int

type source_position = {
  document : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Missing_document of string
  | Invalid_copy_range of {
      document : string;
      start_offset : int;
      end_offset : int;
      length : int;
    }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of {
      document : string;
      offset : int;
      length : int;
    }
  | Unmapped

module Names = Map.Make (String)

type indexed_document = {
  name : string;
  content : string;
  line_starts : int array;
}

type segment = {
  generated_start : int;
  generated_end : int;
  source_start : int;
  source : indexed_document;
}

type t = {
  text : string;
  documents : indexed_document Names.t;
  segments : segment array;
}

let line_starts content =
  let starts = ref [0] in
  String.iteri
    (fun i byte -> if byte = '\n' then starts := (i + 1) :: !starts)
    content;
  Array.of_list (List.rev !starts)

let build (documents : document list) fragments =
  let rec index_documents indexed = function
    | [] -> Ok indexed
    | (doc : document) :: rest ->
        if Names.mem doc.name indexed then Error (Duplicate_document doc.name)
        else
          let source = {
            name = doc.name;
            content = doc.content;
            line_starts = line_starts doc.content;
          } in
          index_documents (Names.add doc.name source indexed) rest
  in
  match index_documents Names.empty documents with
  | Error error -> Error error
  | Ok documents ->
      let buffer = Buffer.create 256 in
      let rec append segments = function
        | [] ->
            Ok {
              text = Buffer.contents buffer;
              documents;
              segments = Array.of_list (List.rev segments);
            }
        | Literal text :: rest ->
            Buffer.add_string buffer text;
            append segments rest
        | Copy (name, start_offset, end_offset) :: rest ->
            match Names.find_opt name documents with
            | None -> Error (Missing_document name)
            | Some source ->
                let length = String.length source.content in
                if start_offset < 0 || end_offset < start_offset
                   || end_offset > length then
                  Error (Invalid_copy_range {
                    document = name; start_offset; end_offset; length;
                  })
                else
                  let count = end_offset - start_offset in
                  let generated_start = Buffer.length buffer in
                  Buffer.add_substring buffer source.content start_offset count;
                  let segments =
                    if count = 0 then segments
                    else {
                      generated_start;
                      generated_end = Buffer.length buffer;
                      source_start = start_offset;
                      source;
                    } :: segments
                  in
                  append segments rest
      in
      append [] fragments

let generated_text map = map.text

let position (source : indexed_document) offset =
  (* Cerca l'ultimo inizio di riga non successivo al byte richiesto. *)
  let low = ref 0 in
  let high = ref (Array.length source.line_starts) in
  while !low < !high do
    let middle = !low + ((!high - !low) / 2) in
    if source.line_starts.(middle) <= offset then low := middle + 1
    else high := middle
  done;
  let index = !low - 1 in
  {
    document = source.name;
    offset;
    line = index + 1;
    column = offset - source.line_starts.(index) + 1;
  }

let to_source map offset =
  let length = String.length map.text in
  if offset < 0 || offset >= length then
    Error (Generated_offset_out_of_bounds { offset; length })
  else
    (* Cerca l'ultimo segmento copiato che inizia entro l'offset. *)
    let low = ref 0 in
    let high = ref (Array.length map.segments) in
    while !low < !high do
      let middle = !low + ((!high - !low) / 2) in
      if map.segments.(middle).generated_start <= offset then
        low := middle + 1
      else high := middle
    done;
    if !low = 0 then Error Unmapped
    else
      let segment = map.segments.(!low - 1) in
      if offset >= segment.generated_end then Error Unmapped
      else
        let source_offset =
          segment.source_start + (offset - segment.generated_start)
        in
        Ok (position segment.source source_offset)

let to_generated map name offset =
  match Names.find_opt name map.documents with
  | None -> Error (Missing_document name)
  | Some source ->
      let length = String.length source.content in
      if offset < 0 || offset >= length then
        Error (Source_offset_out_of_bounds { document = name; offset; length })
      else
        let reversed =
          Array.fold_left
            (fun offsets segment ->
              if segment.source.name <> name || offset < segment.source_start
              then offsets
              else
                let delta = offset - segment.source_start in
                if delta < segment.generated_end - segment.generated_start then
                  (segment.generated_start + delta) :: offsets
                else offsets)
            [] map.segments
        in
        Ok (List.rev reversed)
