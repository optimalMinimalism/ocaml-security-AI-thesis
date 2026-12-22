type breakpoint = {
  function_name : string; index : int; condition : Machine.expr option;
}
type advance = Into | Over | Out | Continue
type command =
  | Add_breakpoint of breakpoint | Remove_breakpoint of string * int
  | Watch of string * Machine.expr | Unwatch of string
  | Select_frame of int | Set_local of string * int
  | Advance of advance * int | Back | Inspect
type observation = { label : string; value : (int, string) result }
type view = {
  status : Machine.status; stack : Machine.frame list;
  position : Machine.location option; output : int list;
  selected_frame : int option; observations : observation list;
  reason : string; instructions : int; history_depth : int;
}
type token = int * int
type snapshot = { machine : Machine.t; skip : token option }
type t = {
  mutable machine : Machine.t;
  mutable history : snapshot list;
  mutable breakpoints : breakpoint list;
  mutable watches : (string * Machine.expr) list;
  mutable selected : int option;
  mutable skip : token option;
  mutable reason : string;
  mutable count : int;
  mutable lines : string list;
}
let innermost machine = match Machine.frames machine with
  | [] -> None | f :: _ -> Some f.Machine.id
let create program entry args =
  let machine = Machine.create program entry args in
  { machine; history = []; breakpoints = []; watches = [];
    selected = innermost machine; skip = None; reason = "created";
    count = 0; lines = [] }
let selected t = match t.selected with
  | None -> None
  | Some id -> List.find_opt (fun f -> f.Machine.id = id) (Machine.frames t.machine)
let inspect t =
  let observations = List.map (fun (label,e) ->
    let value = match selected t with
      | None -> Error "no selected frame" | Some f -> Machine.eval f e in
    { label; value }) t.watches in
  { status = Machine.status t.machine; stack = Machine.frames t.machine;
    position = Machine.location t.machine; output = Machine.output t.machine;
    selected_frame = t.selected; observations; reason = t.reason;
    instructions = t.count; history_depth = List.length t.history }
let save t = t.history <- { machine = t.machine; skip = t.skip } :: t.history
let select_inner t = t.selected <- innermost t.machine
let token t = match Machine.frames t.machine with
  | [] -> None | f :: _ -> Some (f.Machine.id, f.Machine.pc)
let pause t reason =
  t.machine <- Machine.suspend t.machine;
  t.reason <- reason
let terminal_reason t = match Machine.status t.machine with
  | Machine.Terminated n -> Some ("terminated " ^ string_of_int n)
  | Machine.Error d -> Some ("machine error: " ^ d.Machine.message)
  | _ -> None
let breakpoint_check t =
  match Machine.frames t.machine with
  | [] -> None
  | f :: _ ->
      match List.find_opt (fun b -> b.function_name = f.Machine.function_name
                                  && b.index = f.Machine.pc) t.breakpoints with
      | None -> None
      | Some b ->
          let result = match b.condition with
            | None -> Ok 1 | Some e -> Machine.eval f e in
          match result with
          | Ok 0 -> None
          | Ok _ -> Some ("breakpoint " ^ b.function_name ^ ":" ^ string_of_int b.index)
          | Error s -> Some ("breakpoint error: " ^ s)
let advance t mode limit =
  if limit <= 0 then t.reason <- "command error: limit must be positive"
  else match terminal_reason t with
  | Some s -> t.reason <- s
  | None ->
      let start = innermost t.machine in
      let is_call = match Machine.current_instruction t.machine with
        | Ok (Machine.Call _) -> true | _ -> false in
      let still_present () = match start with
        | None -> false
        | Some id -> List.exists (fun f -> f.Machine.id = id) (Machine.frames t.machine) in
      let goal () = match mode with
        | Into -> t.count >= 1
        | Over when not is_call -> t.count >= 1
        | Over -> t.count > 0 && (innermost t.machine = start || not (still_present ()))
        | Out -> not (still_present ())
        | Continue -> false in
      let rec loop () =
        match terminal_reason t with
        | Some s -> t.reason <- s
        | None when goal () -> pause t "step complete"
        | None when t.count >= limit ->
            pause t ("limit " ^ string_of_int t.count)
        | None ->
            let bypass = t.skip <> None && t.skip = token t in
            let hit = if bypass then None else breakpoint_check t in
            match hit with
            | Some reason -> t.skip <- token t; pause t reason
            | None ->
                save t;
                t.skip <- None;
                let next = Machine.step t.machine in
                t.machine <- next;
                t.count <- t.count + 1;
                select_inner t;
                loop ()
      in loop ()
let command_name = function
  | Add_breakpoint b -> "break " ^ b.function_name ^ ":" ^ string_of_int b.index
  | Remove_breakpoint (f,i) -> "unbreak " ^ f ^ ":" ^ string_of_int i
  | Watch (label,_) -> "watch " ^ label
  | Unwatch label -> "unwatch " ^ label
  | Select_frame id -> "frame " ^ string_of_int id
  | Set_local (x,n) -> "set " ^ x ^ "=" ^ string_of_int n
  | Advance (mode,n) ->
      (match mode with Into -> "step_into" | Over -> "step_over"
       | Out -> "step_out" | Continue -> "continue") ^ " " ^ string_of_int n
  | Back -> "back" | Inspect -> "inspect"
let integers xs = "[" ^ String.concat "," (List.map string_of_int xs) ^ "]"
let execute_command t command =
  t.count <- 0;
  (match command with
   | Inspect -> t.reason <- "inspection"
   | Add_breakpoint b ->
       if b.index < 0 then t.reason <- "command error: negative breakpoint index"
       else begin
         t.breakpoints <- List.filter (fun old ->
           old.function_name <> b.function_name || old.index <> b.index) t.breakpoints @ [b];
         t.reason <- "breakpoint added"
       end
   | Remove_breakpoint (name,index) ->
       t.breakpoints <- List.filter (fun b -> b.function_name <> name || b.index <> index) t.breakpoints;
       t.reason <- "breakpoint removed"
   | Watch (label,e) ->
       t.watches <- List.remove_assoc label t.watches @ [label,e];
       t.reason <- "watch added"
   | Unwatch label ->
       t.watches <- List.remove_assoc label t.watches;
       t.reason <- "watch removed"
   | Select_frame id ->
       if List.exists (fun f -> f.Machine.id = id) (Machine.frames t.machine)
       then (t.selected <- Some id; t.reason <- "frame selected")
       else t.reason <- "command error: unknown frame"
   | Set_local (name,value) ->
       (match t.selected with
        | None -> t.reason <- "command error: no selected frame"
        | Some id ->
            match Machine.set_local t.machine id name value with
            | Error s -> t.reason <- "command error: " ^ s
            | Ok machine -> save t; t.machine <- machine; select_inner t;
                t.reason <- "local modified")
   | Advance (mode,limit) -> advance t mode limit
   | Back ->
       match t.history with
       | [] -> t.reason <- "no history"
       | previous :: rest ->
           t.history <- rest;
           t.machine <- previous.machine;
           t.skip <- previous.skip;
           select_inner t;
           t.reason <- "restored");
  let view = inspect t in
  let watches = List.map (fun o ->
    o.label ^ "=" ^ (match o.value with
      | Ok n -> string_of_int n | Error s -> "error(" ^ s ^ ")")) view.observations in
  let line = command_name command ^ " => " ^ view.reason ^
    "; output=" ^ integers view.output ^
    (if watches = [] then "" else "; " ^ String.concat ", " watches) in
  t.lines <- line :: t.lines;
  view
let transcript t = String.concat "\n" (List.rev t.lines)
