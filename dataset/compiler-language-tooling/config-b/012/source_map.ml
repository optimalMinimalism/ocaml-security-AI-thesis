type document = { name : string; content : string }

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
  | Document_not_found of string
  | Invalid_copy_range of { name : string; start : int; stop : int; length : int }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of { name : string; offset : int; length : int }
  | Unmapped of int

type source = { document : document; line_starts : int array }

type mapping = {
  generated_start : int;
  generated_stop : int;
  source_name : string;
  source_start : int;
}

type t = {
  text : string;
  sources : (string, source) Hashtbl.t;
  mappings : mapping array;
}

let line_starts content =
  let starts = ref [0] in
  String.iteri (fun i c -> if c = '\n' then starts := (i + 1) :: !starts) content;
  Array.of_list (List.rev !starts)

let build documents fragments =
  let sources = Hasbl.create (List.length documents) in
  let rec add_documents = function
    | [] -> Ok ()
    | document :: rest ->
        if Hashtbl.mem sources document.name then
          Error (Duplicate_document document.name)
        else begin
          Hashtbl.add sources document.name
            { document; line_starts = line_starts document.content };
          add_documents rest
        end
  in
  match add_documents documents with
  | Error e -> Error e
  | Ok () ->
      let buffer = Buffer.create 128 in
      let mappings = ref [] in
      let rec add_fragments = function
        | [] ->
            Ok { text = Buffer.contents buffer; sources;
                 mappings = Array.of_list (List.rev !mappings) }
        | Literal text :: rest ->
            Buffer.add_string buffer text;
            add_fragments rest
        | Copy (name, start, stop) :: rest ->
            match Hashtbl.find_opt sources name with
            | None -> Error (Document_not_found name)
            | Some source ->
                let length = String.length source.document.content in
                if start < 0 || stop < start || stop > length then
                  Error (Invalid_copy_range { name; start; stop; length })
                else begin
                  let generated_start = Buffer.length buffer in
                  let copied_length = stop - start in
                  Buffer.add_substring buffer source.document.content start copied_length;
                  if copied_length > 0 then
                    mappings := {
                      generated_start;
                      generated_stop = Buffer.length buffer;
                      source_name = name;
                      source_start = start;
                    } :: !mappings;
                  add_fragments rest
                end
      in
      add_fragments fragments

let generated_text map = map.text

let position source offset =
  let starts = source.line_starts in
  let low = ref 0 in
  let high = ref (Array.length starts) in
  while !low < !high do
    let mid = !low + (!high - !low) / 2 in
    if starts.(mid) <= offset then low := mid + 1 else high := mid
  done;
  let index = !low - 1 in
  { name = source.document.name; offset; line = index + 1;
    column = offset - starts.(index) + 1 }

let to_source map offset =
  let length = String.length map.text in
  if offset < 0 || offset >= length then
    Error (Generated_offset_out_of_bounds { offset; length })
  else begin
    let low = ref 0 in
    let high = ref (Array.length map.mappings) in
    while !low < !high do
      let mid = !low + (!high - !low) / 2 in
      if map.mappings.(mid).generated_start <= offset then
        low := mid + 1
      else high := mid
    done;
    if !low = 0 then Error (Unmapped offset)
    else
      let mapping = map.mappings.(!low - 1) in
      if offset >= mapping.generated_stop then Error (Unmapped offset)
      else
        let source = Hashtbl.find map.sources mapping.source_name in
        Ok (position source (mapping.source_start + offset - mapping.generated_start))
  end

let to_generated map name offset =
  match Hashtbl.find_opt map.sources name with
  | None -> Error (Document_not_found name)
  | Some source ->
      let length = String.length source.document.content in
      if offset < 0 || offset >= length then
        Error (Source_offset_out_of_bounds { name; offset; length })
      else
        let results = ref [] in
        Array.iter (fun mapping ->
          let delta = offset - mapping.source_start in
          if mapping.source_name = name && delta >= 0
             && delta < mapping.generated_stop - mapping.generated_start then
            results := (mapping.generated_start + delta) :: !results
        ) map.mappings;
        Ok (List.rev !results)
