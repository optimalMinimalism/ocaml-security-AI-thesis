type error = { offset : int; message : string }

type operation =
  | Nop
  | Push of int
  | Add
  | Load of int
  | Store of int
  | Jmp of int
  | Jz of int
  | Halt

type instruction = {
  offset : int;
  length : int;
  operation : operation;
}

module Offsets = Map.Make (Int)

let unsigned_byte program offset = Char.code (Bytes.get program offset)

let signed_word program offset =
  let value =
    unsigned_byte program offset
    lor (unsigned_byte program (offset + 1) lsl 8)
  in
  if value land 0x8000 <> 0 then value - 0x10000 else value

let decode program =
  let size = Bytes.length program in
  let rec loop offset instructions =
    if offset = size then Ok (List.rev instructions)
    else
      let opcode = unsigned_byte program offset in
      let descriptor =
        match opcode with
        | 0x00 -> Some ("NOP", 1)
        | 0x01 -> Some ("PUSH", 3)
        | 0x02 -> Some ("ADD", 1)
        | 0x03 -> Some ("LOAD", 2)
        | 0x04 -> Some ("STORE", 2)
        | 0x10 -> Some ("JMP", 3)
        | 0x11 -> Some ("JZ", 3)
        | 0xFF -> Some ("HALT", 1)
        | _ -> None
      in
      match descriptor with
      | None ->
          Error {
            offset;
            message = Printf.sprintf "Opcode sconosciuto: 0x%02X" opcode;
          }
      | Some (mnemonic, length) ->
          if size - offset < length then
            Error {
              offset;
              message = Printf.sprintf
                "Istruzione %s troncata: richiesti %d byte, disponibili %d"
                mnemonic length (size - offset);
            }
          else
            let operation =
              match opcode with
              | 0x00 -> Nop
              | 0x01 -> Push (signed_word program (offset + 1))
              | 0x02 -> Add
              | 0x03 -> Load (unsigned_byte program (offset + 1))
              | 0x04 -> Store (unsigned_byte program (offset + 1))
              | 0x10 -> Jmp (signed_word program (offset + 1))
              | 0x11 -> Jz (signed_word program (offset + 1))
              | _ -> Halt
            in
            let instruction = { offset; length; operation } in
            loop (offset + length) (instruction :: instructions)
  in
  loop 0 []

let jump_displacement = function
  | Jmp displacement | Jz displacement -> Some displacement
  | Nop | Push _ | Add | Load _ | Store _ | Halt -> None

(* Int64 evita overflow nel calcolo di destinazioni fuori dal programma,
   anche su piattaforme con interi OCaml a 31 bit. *)
let destination (instruction : instruction) displacement =
  Int64.add
    (Int64.of_int (instruction.offset + instruction.length))
    (Int64.of_int displacement)

let resolve size instructions =
  let starts =
    List.fold_left
      (fun starts (instruction : instruction) ->
        Offsets.add instruction.offset () starts)
      Offsets.empty instructions
  in
  let rec check targets = function
    | [] ->
        let _, labels =
          Offsets.fold
            (fun target () (index, labels) ->
              (index + 1, Offsets.add target ("L" ^ string_of_int index) labels))
            targets (0, Offsets.empty)
        in
        Ok labels
    | instruction :: rest ->
        match jump_displacement instruction.operation with
        | None -> check targets rest
        | Some displacement ->
            let target = destination instruction displacement in
            if Int64.compare target 0L < 0
               || Int64.compare target (Int64.of_int size) >= 0 then
              Error {
                offset = instruction.offset;
                message = Printf.sprintf
                  "Salto verso offset esterno al programma: %Ld" target;
              }
            else
              let target = Int64.to_int target in
              if not (Offsets.mem target starts) then
                Error {
                  offset = instruction.offset;
                  message = Printf.sprintf
                    "Salto verso offset interno agli operandi: %d" target;
                }
              else check (Offsets.add target () targets) rest
  in
  check Offsets.empty instructions

let render instructions labels =
  let buffer = Buffer.create 256 in
  List.iter
    (fun (instruction : instruction) ->
      (match Offsets.find_opt instruction.offset labels with
       | None -> ()
       | Some label ->
           Buffer.add_string buffer label;
           Buffer.add_string buffer ":\n");
      let jump_operand displacement =
        Offsets.find
          (Int64.to_int (destination instruction displacement)) labels
      in
      let text =
        match instruction.operation with
        | Nop -> "NOP"
        | Push value -> Printf.sprintf "PUSH %d" value
        | Add -> "ADD"
        | Load index -> Printf.sprintf "LOAD %d" index
        | Store index -> Printf.sprintf "STORE %d" index
        | Jmp displacement -> "JMP " ^ jump_operand displacement
        | Jz displacement -> "JZ " ^ jump_operand displacement
        | Halt -> "HALT"
      in
      Printf.bprintf buffer "%04X: %s\n" instruction.offset text)
    instructions;
  Buffer.contents buffer

let disassemble program =
  match decode program with
  | Error error -> Error error
  | Ok instructions ->
      match resolve (Bytes.length program) instructions with
      | Error error -> Error error
      | Ok labels -> Ok (render instructions labels)
