type header = {
  id : int;
  flags : int;
  qdcount : int;
  ancount : int;
  nscount : int;
  arcount : int;
}

type question = {
  name : string list;
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  final_offset : int;
}

type error_reason =
  | Incomplete_data of { needed : int; available : int }
  | Unsupported_label of int
  | Cyclic_reference

type parse_error = {
  offset : int;
  reason : error_reason;
}

let ( let* ) result f =
  match result with
  | Ok value -> f value
  | Error error -> Error error

let parse bytes =
  let size = String.length bytes in
  let require offset needed =
    let available = if offset >= size then 0 else size - offset in
    if needed <= available then Ok ()
    else Error { offset; reason = Incomplete_data { needed; available } }
  in
  let byte offset = Char.code bytes.[offset] in
  (* Tous les appels sont precedes d'une verification des bornes. *)
  let u16 offset = (byte offset lsl 8) lor byte (offset + 1) in
  let parse_name start =
    let visited = Hashtbl.create 16 in
    (* [resume] conserve la fin du nom dans le flux original apres
       le premier pointeur; [position] suit sa destination. *)
    let rec walk position resume reversed_labels =
      let* () = require position 1 in
      if Hashtbl.mem visited position then
        Error { offset = position; reason = Cyclic_reference }
      else begin
        Hashtbl.add visited position ();
        let first = byte position in
        match first land 0xc0 with
        | 0x00 ->
            if first = 0 then
              let next =
                match resume with
                | Some offset -> offset
                | None -> position + 1
              in
              Ok (List.rev reversed_labels, next)
            else
              let payload = position + 1 in
              let* () = require payload first in
              let label = String.sub bytes payload first in
              walk (payload + first) resume (label :: reversed_labels)
        | 0xc0 ->
            let* () = require position 2 in
            let target = ((first land 0x3f) lsl 8) lor byte (position + 1) in
            let resume =
              match resume with
              | Some _ -> resume
              | None -> Some (position + 2)
            in
            walk target resume reversed_labels
        | _ ->
            Error { offset = position; reason = Unsupported_label first }
      end
    in
    walk start None []
  in
  let* () = require 0 12 in
  let header = {
    id = u16 0;
    flags = u16 2;
    qdcount = u16 4;
    ancount = u16 6;
    nscount = u16 8;
    arcount = u16 10;
  } in
  let rec read_questions remaining offset reversed_questions =
    if remaining = 0 then
      Ok {
        header;
        questions = List.rev reversed_questions;
        final_offset = offset;
      }
    else
      let* (name, fields_offset) = parse_name offset in
      let* () = require fields_offset 4 in
      let question = {
        name;
        qtype = u16 fields_offset;
        qclass = u16 (fields_offset + 2);
      } in
      read_questions (remaining - 1) (fields_offset + 4)
        (question :: reversed_questions)
  in
  read_questions header.qdcount 12 []
