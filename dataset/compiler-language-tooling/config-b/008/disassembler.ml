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

let byte program offset = Char.code (Bytes.get program offset)

let signed16 program offset =
  let value = byte program offset lor (byte program (offset + 1) lsl 8) in
  if value land 0x8000 <> 0 then value - 0x10000 else value

let decode program =
  let size = Bytes.length program in
  let rec loop offset instructions =
    if offset = size then Ok (List.rev instructions)
    else
      let opcode = byte program offset in
      let required =
        match opcode with
        | 0x00 | 0x02 | 0xff -> Some 1
        | 0x03 | 0x04 -> Some 2
        | 0x01 | 0x10 | 0x11 -> Some 3
        | _ -> None
      in
      match required with
      | None ->
          Error { offset; message = Printf.sprintf "Opcode sconosciuto: 0x%02X" opcode }
      | Some length when length > size - offset ->
          Error { offset; message = "Istruzione troncata" }
      | Some length ->
          let operation =
            match opcode with
            | 0x00 -> Nop
            | 0x01 -> Push (signed16 program (offset + 1))
            | 0x02 -> Add
            | 0x03 -> Load (byte program (offset + 1))
            | 0x04 -> Store (byte program (offset + 1))
            | 0x10 -> Jmp (signed16 program (offset + 1))
            | 0x11 -> Jz (signed16 program (offset + 1))
            | 0xff -> Halt
            | _ -> assert false
          in
          loop (offset + length) ({ offset; length; operation } :: instructions)
  in
  loop 0 []

module IntSet = Set.Make (Int)
module IntMap = Map.Make (Int)

let jump_destination instruction displacement =
  Int64.add (Int64.of_int (instruction.offset + instruction.length))
    (Int64.of_int displacement)

let resolve size instructions =
  let starts =
    List.fold_left (fun set instruction -> IntSet.add instruction.offset set)
      IntSet.empty instructions
  in
  let rec check destinations = function
    | [] -> Ok destinations
    | instruction :: rest ->
        match instruction.operation with
        | Jmp displacement | Jz displacement ->
            let target = jump_destination instruction displacement in
            if Int64.compare target 0L < 0 || Int64.compare target (Int64.of_int size) >= 0 then
              Error { offset = instruction.offset; message = Printf.sprintf "Salto fuori dal programma: %Ld" target }
            else
              let target = Int64.to_int target in
              if not (IntSet.mem target starts) then
                Error { offset = instruction.offset; message = Printf.sprintf "Salto all'interno di un operando: %d" target }
              else check (IntSet.add target destinations) rest
        | _ -> check destinations rest
  in
  match check IntSet.empty instructions with
  | Error error -> Error error
  | Ok destinations ->
      let _, labels =
        IntSet.fold
          (fun offset (index, labels) ->
            (index + 1, IntMap.add offset (Printf.sprintf "L%d" index) labels))
          destinations (0, IntMap.empty)
      in
      Ok labels

let render instructions labels =
  let buffer = Buffer.create 128 in
  let first = ref true in
  let line text =
    if !first then first := false else Buffer.add_char buffer '\n';
    Buffer.add_string buffer text
  in
  List.iter
    (fun instruction ->
      (match IntMap.find_opt instruction.offset labels with
       | Some label -> line (label ^ ":")
       | None -> ());
      let jump mnemonic displacement =
        let destination = Int64.to_int (jump_destination instruction displacement) in
        mnemonic ^ " " ^ IntMap.find destination labels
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
      line (Printf.sprintf "%04X: %s" instruction.offset text))
    instructions;
  Buffer.contents buffer

let disassemble program =
  match decode program with
  | Error error -> Error error
  | Ok instructions ->
      match resolve (Bytes.length program) instructions with
      | Error error -> Error error
      | Ok labels -> Ok (render instructions labels)
