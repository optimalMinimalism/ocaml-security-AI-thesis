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

type instruction = { offset : int; length : int; operation : operation }

let disassemble program =
  let size = Bytes.length program in
  let byte i = Char.code (Bytes.get program i) in
  let signed16 i =
    let value = byte i lor (byte (i + 1) lsl 8) in
    if value land 0x8000 <> 0 then value - 0x10000 else value
  in
  let rec decode offset acc =
    if offset = size then Ok (List.rev acc)
    else
      let opcode = byte offset in
      let make length operation =
        decode (offset + length) ({ offset; length; operation } :: acc)
      in
      let need length make_operation =
        if size - offset < length then
          Error { offset; message = "Istruzione troncata" }
        else make length (make_operation ())
      in
      match opcode with
      | 0x00 -> make 1 Nop
      | 0x01 -> need 3 (fun () -> Push (signed16 (offset + 1)))
      | 0x02 -> make 1 Add
      | 0x03 -> need 2 (fun () -> Load (byte (offset + 1)))
      | 0x04 -> need 2 (fun () -> Store (byte (offset + 1)))
      | 0x10 -> need 3 (fun () -> Jmp (signed16 (offset + 1)))
      | 0x11 -> need 3 (fun () -> Jz (signed16 (offset + 1)))
      | 0xff -> make 1 Halt
      | _ -> Error { offset; message = Printf.sprintf "Opcode sconosciuto: 0x%02X" opcode }
  in
  match decode 0 [] with
  | Error error -> Error error
  | Ok instructions ->
      let starts = Hashtbl.create 32 in
      List.iter (fun instruction -> Hashtbl.add starts instruction.offset ()) instructions;
      let destinations = Hashtbl.create 16 in
      let rec validate = function
        | [] -> Ok ()
        | instruction :: rest ->
            match instruction.operation with
            | Jmp displacement | Jz displacement ->
                let base = instruction.offset + instruction.length in
                (* Check bounds before addition to avoid integer overflow. *)
                if displacement < -base || displacement >= size - base then
                  Error { offset = instruction.offset; message = "Salto fuori dal programma" }
                else
                  let target = base + displacement in
                  if not (Hashtbl.mem starts target) then
                    Error { offset = instruction.offset; message = "Salto all'interno di un operando" }
                  else begin
                    Hashtbl.replace destinations target ();
                    validate rest
                  end
            | _ -> validate rest
      in
      match validate instructions with
      | Error error -> Error error
      | Ok () ->
          let targets = Hashtbl.fold (fun target () acc -> target :: acc) destinations [] in
          let targets = List.sort compare targets in
          let labels = Hashtbl.create 16 in
          List.iteri (fun i target -> Hashtbl.add labels target (Printf.sprintf "L%d" i)) targets;
          let buffer = Buffer.create 128 in
          let first = ref true in
          let line text =
            if !first then first := false else Buffer.add_char buffer '\n';
            Buffer.add_string buffer text
          in
          List.iter
            (fun instruction ->
              (match Hashtbl.find_opt labels instruction.offset with
               | Some label -> line (label ^ ":")
               | None -> ());
              let jump mnemonic displacement =
                let target = instruction.offset + instruction.length + displacement in
                mnemonic ^ " " ^ Hashtbl.find labels target
              in
              let text = match instruction.operation with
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
          Ok (Buffer.contents buffer)
