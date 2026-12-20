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

let unsigned_byte program offset = Char.code (Bytes.get program offset)

let signed_word program offset =
  let value =
    unsigned_byte program offset
    lor (unsigned_byte program (offset + 1) lsl 8)
  in
  if value land 0x8000 <> 0 then value - 0x10000 else value

let decode program =
  let program_length = Bytes.length program in
  let rec loop offset instructions =
    if offset = program_length then Ok (List.rev instructions)
    else
      let opcode = unsigned_byte program offset in
      let emit length operation =
        loop (offset + length)
          ({ offset; length; operation } :: instructions)
      in
      let operand length mnemonic read =
        if program_length - offset < length then
          Error {
            offset;
            message = Printf.sprintf "Istruzione %s troncata" mnemonic;
          }
        else emit length (read ())
      in
      match opcode with
      | 0x00 -> emit 1 Nop
      | 0x01 ->
          operand 3 "PUSH"
            (fun () -> Push (signed_word program (offset + 1)))
      | 0x02 -> emit 1 Add
      | 0x03 ->
          operand 2 "LOAD"
            (fun () -> Load (unsigned_byte program (offset + 1)))
      | 0x04 ->
          operand 2 "STORE"
            (fun () -> Store (unsigned_byte program (offset + 1)))
      | 0x10 ->
          operand 3 "JMP"
            (fun () -> Jmp (signed_word program (offset + 1)))
      | 0x11 ->
          operand 3 "JZ"
            (fun () -> Jz (signed_word program (offset + 1)))
      | 0xFF -> emit 1 Halt
      | _ ->
          Error {
            offset;
            message = Printf.sprintf "Opcode sconosciuto: 0x%02X" opcode;
          }
  in
  loop 0 []

(* Int64 evita overflow nel calcolo prima del controllo dei limiti. *)
let jump_target (instruction : instruction) displacement =
  Int64.add
    (Int64.add (Int64.of_int instruction.offset)
       (Int64.of_int instruction.length))
    (Int64.of_int displacement)

let resolve program_length instructions =
  let starts = Hashtbl.create 16 in
  List.iter
    (fun (instruction : instruction) ->
      Hashtbl.add starts instruction.offset ())
    instructions;
  let destinations = Hashtbl.create 16 in
  let rec validate = function
    | [] ->
        let sorted =
          Hashtbl.fold (fun target () acc -> target :: acc) destinations []
          |> List.sort Int.compare
        in
        let labels = Hashtbl.create 16 in
        List.iteri
          (fun index target ->
            Hashtbl.add labels target (Printf.sprintf "L%d" index))
          sorted;
        Ok labels
    | (instruction : instruction) :: rest ->
        match instruction.operation with
        | Jmp displacement | Jz displacement ->
            let target = jump_target instruction displacement in
            if Int64.compare target 0L < 0
               || Int64.compare target (Int64.of_int program_length) >= 0
            then
              Error {
                offset = instruction.offset;
                message =
                  Printf.sprintf "Salto fuori dal programma: destinazione %Ld"
                    target;
              }
            else
              let target = Int64.to_int target in
              if not (Hashtbl.mem starts target) then
                Error {
                  offset = instruction.offset;
                  message =
                    Printf.sprintf
                      "Salto all'interno di un operando: destinazione %d"
                      target;
                }
              else begin
                Hashtbl.replace destinations target ();
                validate rest
              end
        | _ -> validate rest
  in
  validate instructions

let render instructions labels =
  let output = Buffer.create 256 in
  List.iter
    (fun (instruction : instruction) ->
      (match Hashtbl.find_opt labels instruction.offset with
       | Some label -> Printf.bprintf output "%s:\n" label
       | None -> ());
      let jump mnemonic displacement =
        let target =
          Int64.to_int (jump_target instruction displacement)
        in
        Printf.sprintf "%s %s" mnemonic (Hashtbl.find labels target)
      in
      let text =
        match instruction.operation with
        | Nop -> "NOP"
        | Push value -> Printf.sprintf "PUSH %d" value
        | Add -> "ADD"
        | Load index -> Printf.sprintf "LOAD %d" index
        | Store index -> Printf.sprintf "STORE %d" index
        | Jmp displacement -> jump "JMP" displacement
        | Jz displacement -> jump "JZ" displacement
        | Halt -> "HALT"
      in
      Printf.bprintf output "%04X: %s\n" instruction.offset text)
    instructions;
  Buffer.contents output

let disassemble program =
  match decode program with
  | Error error -> Error error
  | Ok instructions ->
      match resolve (Bytes.length program) instructions with
      | Error error -> Error error
      | Ok labels -> Ok (render instructions labels)
