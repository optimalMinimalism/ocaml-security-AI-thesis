open Machine
type breakpoint = { func : string; pc : int; condition : expr option }
type command = Add_breakpoint of breakpoint | Remove_breakpoint of string * int | Step_into | Step_over | Step_out | Continue | Back | Select_frame of int | Watch of string * expr | Remove_watch of string | Set_variable of string * int
type view = { machine : state; selected : int option; watches : (string * (int, string) result) list; reason : string }
type session = { program : program; mutable machine : state; mutable history : state list; mutable selected : int option; mutable breakpoints : breakpoint list; mutable watches : (string * expr) list; mutable reason : string; mutable skip : (int * string * int) option }
let top s = match s.machine.stack with [] -> None | f :: _ -> Some f.id
let create program = let machine = Machine.create program in { program; machine; history = []; selected = (match machine.stack with [] -> None | f :: _ -> Some f.id); breakpoints = []; watches = []; reason = "inizio"; skip = None }
let inspect s =
  let frame = match s.selected with None -> None | Some id -> List.find_opt (fun f -> f.id = id) s.machine.stack in
  let watches = List.map (fun (name,e) -> name, (match frame with None -> Error "frame selezionato assente" | Some f -> eval f e)) s.watches in
  { machine = s.machine; selected = s.selected; watches; reason = s.reason }
let record s state = s.history <- s.machine :: s.history; s.machine <- state; s.selected <- top s; s.skip <- None
let breakpoint s f =
  let rec check = function
    | [] -> Ok false
    | b :: bs when b.func = f.func && b.pc = f.pc -> (match b.condition with None -> Ok true | Some e -> match eval f e with Error e -> Error e | Ok 0 -> check bs | Ok _ -> Ok true)
    | _ :: bs -> check bs in check s.breakpoints
let run s limit cmd =
  if limit <= 0 then s.reason <- "errore comando: limite non positivo" else
  match s.machine.status, s.machine.stack with
  | Terminated, _ -> s.reason <- "terminato"
  | Error e, _ -> s.reason <- "errore macchina: " ^ e
  | _, [] -> s.reason <- "errore comando: stack vuoto"
  | _, start :: _ ->
    let start_id = start.id in
    let is_call = match instruction s.program s.machine with Ok (Call _) -> true | _ -> false in
    let rec loop count =
      match s.machine.status with
      | Terminated -> s.reason <- "terminato"
      | Error e -> s.reason <- "errore macchina: " ^ e
      | Ready | Suspended ->
        let present = List.exists (fun f -> f.id = start_id) s.machine.stack in
        let goal = count > 0 && (match cmd with Step_into -> true | Step_over -> if is_call then (match s.machine.stack with f :: _ -> f.id = start_id | [] -> true) else true | Step_out -> not present | _ -> false) in
        if goal then s.reason <- "passo completato"
        else if count >= limit then s.reason <- Printf.sprintf "limite: %d istruzioni" count
        else match s.machine.stack with
          | [] -> s.reason <- "errore comando: stack vuoto"
          | f :: _ ->
            let key = (f.id, f.func, f.pc) in
            let skip = s.skip = Some key in
            if s.skip <> None then s.skip <- None;
            let result = if skip then Ok false else breakpoint s f in
            match result with
            | Error e -> s.reason <- "errore condizione breakpoint: " ^ e
            | Ok true -> s.skip <- Some key; s.reason <- "breakpoint"
            | Ok false -> let next = Machine.step s.program s.machine in record s next; loop (count + 1)
    in loop 0
let execute_command s ~limit cmd =
  (match cmd with
  | Add_breakpoint b -> s.breakpoints <- b :: List.filter (fun x -> x.func <> b.func || x.pc <> b.pc) s.breakpoints; s.reason <- "breakpoint aggiunto"
  | Remove_breakpoint (fn,pc) -> s.breakpoints <- List.filter (fun x -> x.func <> fn || x.pc <> pc) s.breakpoints; s.reason <- "breakpoint rimosso"
  | Watch (name,e) -> s.watches <- s.watches @ [name,e]; s.reason <- "osservazione aggiunta"
  | Remove_watch name -> s.watches <- List.filter (fun (n,_) -> n <> name) s.watches; s.reason <- "osservazione rimossa"
  | Select_frame id -> if List.exists (fun f -> f.id = id) s.machine.stack then (s.selected <- Some id; s.reason <- "frame selezionato") else s.reason <- "errore comando: frame assente"
  | Back -> (match s.history with [] -> s.reason <- "cronologia vuota" | state :: rest -> s.history <- rest; s.machine <- state; s.selected <- top s; s.skip <- None; s.reason <- "indietro")
  | Set_variable (name,value) -> (match s.machine.status, s.selected with
      | (Ready | Suspended), Some id -> (match List.find_opt (fun f -> f.id = id) s.machine.stack with
          | None -> s.reason <- "errore comando: frame assente"
          | Some f when not (List.mem_assoc name f.locals) -> s.reason <- "errore comando: variabile assente"
          | Some _ -> let stack = List.map (fun f -> if f.id = id then set_local f name value else f) s.machine.stack in record s { s.machine with stack; status = Suspended }; s.reason <- "variabile modificata")
      | _ -> s.reason <- "errore comando: macchina non sospesa")
  | (Step_into | Step_over | Step_out | Continue) as c -> run s limit c);
  inspect s
let format_view v =
  let status = match v.machine.status with Ready -> "pronto" | Suspended -> "sospeso" | Terminated -> "terminato" | Error e -> "errore(" ^ e ^ ")" in
  let frames = List.map (fun f -> Printf.sprintf "#%d %s:%d {%s}" f.id f.func f.pc (String.concat "," (List.map (fun (k,v) -> k ^ "=" ^ string_of_int v) (List.sort compare f.locals)))) v.machine.stack in
  let watches = List.map (fun (n,r) -> n ^ "=" ^ (match r with Ok x -> string_of_int x | Error e -> "errore(" ^ e ^ ")")) v.watches in
  Printf.sprintf "%s | %s | stack=[%s] | selezione=%s | output=[%s] | osservazioni=[%s]" v.reason status (String.concat "; " frames) (match v.selected with None -> "-" | Some n -> string_of_int n) (String.concat "," (List.map string_of_int v.machine.output)) (String.concat "," watches)
