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
  | Unexpected_end of { needed : int; available : int }
  | Unsupported_label of int
  | Pointer_out_of_bounds of int
  | Cyclic_reference of int

type parse_error = {
  offset : int;
  reason : error_reason;
}

let ( let* ) result f =
  match result with
  | Ok value -> f value
  | Error error -> Error error

let parse packet =
  let length = String.length packet in
  let fail offset reason = Error { offset; reason } in
  (* Tutti gli offset passati a require sono non negativi. *)
  let require offset needed =
    let available = if offset <= length then length - offset else 0 in
    if offset > length || needed > available then
      fail offset (Unexpected_end { needed; available })
    else Ok ()
  in
  let byte offset = Char.code packet.[offset] in
  let u16 offset = (byte offset lsl 8) lor byte (offset + 1) in
  let parse_name start =
    (* Una visita e' locale a un nome: nomi diversi possono legittimamente
       condividere la stessa destinazione di compressione. *)
    let visited = Hashtbl.create 16 in
    let rec walk cursor resume labels =
      let* () = require cursor 1 in
      if Hashtbl.mem visited cursor then
        fail cursor (Cyclic_reference cursor)
      else begin
        Hashtbl.add visited cursor ();
        let first = byte cursor in
        match first land 0xc0 with
        | 0x00 ->
            if first = 0 then
              let next =
                match resume with
                | Some offset -> offset
                | None -> cursor + 1
              in
              Ok (List.rev labels, next)
            else
              let* () = require (cursor + 1) first in
              let label = String.sub packet (cursor + 1) first in
              walk (cursor + 1 + first) resume (label :: labels)
        | 0xc0 ->
            let* () = require cursor 2 in
            let target = ((first land 0x3f) lsl 8) lor byte (cursor + 1) in
            if target >= length then
              fail cursor (Pointer_out_of_bounds target)
            else
              let resume =
                match resume with
                | Some _ -> resume
                | None -> Some (cursor + 2)
              in
              walk target resume labels
        | _ -> fail cursor (Unsupported_label first)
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
  let rec read_questions remaining offset reversed =
    if remaining = 0 then
      Ok {
        header;
        questions = List.rev reversed;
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
        (question :: reversed)
  in
  read_questions header.qdcount 12 []
