type breakpoint = { function_name : string; index : int; condition : Machine.expr option }
type command = Add_breakpoint of breakpoint | Remove_breakpoint of string * int
             | Clear_breakpoints | Step_into | Step_over | Step_out | Continue
             | Back | Select_frame of int | Watch of string * Machine.expr
             | Unwatch of string | Set_local of string * int
type stop_reason = Initial | Configured | Selected | Modified | Rewound
                 | No_history | Completed of int | Breakpoint of Machine.position
                 | Limit of int | Ended of int | Fault of Machine.diagnostic
                 | Command_error of string | Breakpoint_error of Machine.position * string
type observation = { label : string; expression : Machine.expr; value : (int, string) result }
type view = { stack : Machine.frame list; position : Machine.position option;
              output : int list; status : Machine.status; selected_frame : int option;
              observations : observation list; reason : stop_reason; history_depth : int }
type t = { machine : Machine.t; history : Machine.t list; limit : int;
           breakpoints : breakpoint list; watches : (string * Machine.expr) list;
           selected : int option; skip : (int * Machine.position) option;
           reason : stop_reason; log : string list }
let innermost m = match Machine.frames m with [] -> None | f :: _ -> Some f.Machine.id
let create ~limit functions ~entry ~arguments =
  if limit <= 0 then invalid_arg "instruction limit must be positive";
  let machine = Machine.create functions entry arguments in
  { machine; history = []; limit; breakpoints = []; watches = [];
    selected = innermost machine; skip = None; reason = Initial; log = [] }
let inspect t =
  let frame = List.find_opt (fun f -> Some f.Machine.id = t.selected) (Machine.frames t.machine) in
  let observations = List.map (fun (label,expression) ->
    let value = match frame with None -> Error "no selected frame" | Some f -> Machine.eval f expression in
    { label; expression; value }) t.watches in
  { stack = Machine.frames t.machine; position = Machine.position t.machine;
    output = Machine.output t.machine; status = Machine.status t.machine;
    selected_frame = t.selected; observations; reason = t.reason;
    history_depth = List.length t.history }
let pos (p : Machine.position) = Printf.sprintf "%s:%d" p.function_name p.index
let reason_string = function
  | Initial -> "initial" | Configured -> "configured" | Selected -> "selected"
  | Modified -> "modified" | Rewound -> "back" | No_history -> "no-history"
  | Completed n -> Printf.sprintf "completed(%d)" n
  | Breakpoint p -> "breakpoint(" ^ pos p ^ ")"
  | Limit n -> Printf.sprintf "limit(%d)" n
  | Ended n -> Printf.sprintf "ended(%d)" n
  | Fault d -> "fault(" ^ (match d.Machine.position with None -> "-" | Some p -> pos p) ^ "," ^ d.message ^ ")"
  | Command_error e -> "command-error(" ^ e ^ ")"
  | Breakpoint_error (p,e) -> "breakpoint-error(" ^ pos p ^ "," ^ e ^ ")"
let render_view v =
  let locals xs = xs |> List.sort (fun (a,_) (b,_) -> String.compare a b)
    |> List.map (fun (x,n) -> x ^ "=" ^ string_of_int n) |> String.concat "," in
  let stack = List.map (fun (f : Machine.frame) -> Printf.sprintf "#%d:%s:%d{%s}" f.id f.function_name f.pc (locals f.locals)) v.stack |> String.concat ";" in
  let status = match v.status with Machine.Ready -> "ready" | Machine.Suspended -> "suspended"
    | Machine.Terminated n -> "terminated:" ^ string_of_int n | Machine.Error _ -> "error" in
  let watches = List.map (fun o -> o.label ^ "=" ^ (match o.value with Ok n -> string_of_int n | Error e -> "error:" ^ e)) v.observations |> String.concat ";" in
  Printf.sprintf "state=%s pos=%s stack=[%s] selected=%s output=[%s] watches=[%s] history=%d stop=%s"
    status (match v.position with None -> "-" | Some p -> pos p) stack
    (match v.selected_frame with None -> "-" | Some id -> string_of_int id)
    (String.concat "," (List.map string_of_int v.output)) watches v.history_depth (reason_string v.reason)
let command_string = function
  | Add_breakpoint b -> Printf.sprintf "break %s:%d%s" b.function_name b.index
      (match b.condition with None -> "" | Some e -> " if " ^ Machine.string_of_expr e)
  | Remove_breakpoint (f,i) -> Printf.sprintf "remove %s:%d" f i
  | Clear_breakpoints -> "clear" | Step_into -> "step_into" | Step_over -> "step_over"
  | Step_out -> "step_out" | Continue -> "continue" | Back -> "back"
  | Select_frame id -> "select " ^ string_of_int id
  | Watch (label,e) -> "watch " ^ label ^ "=" ^ Machine.string_of_expr e
  | Unwatch label -> "unwatch " ^ label
  | Set_local (x,n) -> Printf.sprintf "set %s=%d" x n
let advance t command =
  let origin = innermost t.machine in
  let is_call = match Machine.current_instruction t.machine with Ok (Machine.Call _) -> true | _ -> false in
  let goal m = match command with
    | Step_into -> true
    | Step_over when not is_call -> true
    | Step_over -> innermost m = origin
    | Step_out -> not (List.exists (fun f -> Some f.Machine.id = origin) (Machine.frames m))
    | _ -> false in
  let stop t reason = { t with machine = Machine.suspend t.machine; reason } in
  let rec loop t count = match Machine.status t.machine with
    | Machine.Terminated n -> { t with reason = Ended n }
    | Machine.Error d -> { t with reason = Fault d }
    | Machine.Ready | Machine.Suspended ->
      if count > 0 && goal t.machine then stop t (Completed count)
      else
        let key = match Machine.frames t.machine, Machine.position t.machine with
          | f :: _, Some p -> Some (f.Machine.id,p) | _ -> None in
        let bypass = key <> None && t.skip = key in
        let hit = if bypass then None else
          match Machine.frames t.machine, Machine.position t.machine with
          | f :: _, Some p ->
            (match List.find_opt (fun b -> b.function_name = p.function_name && b.index = p.index) t.breakpoints with
            | None -> None
            | Some b -> match b.condition with
              | None -> Some (Breakpoint p)
              | Some e -> match Machine.eval f e with
                | Ok 0 -> None | Ok _ -> Some (Breakpoint p)
                | Error e -> Some (Breakpoint_error (p,e)))
          | _ -> None in
        match hit with
        | Some reason -> stop { t with skip = (match reason with Breakpoint _ -> key | _ -> None) } reason
        | None ->
          if count >= t.limit then stop t (Limit count)
          else let machine = Machine.step t.machine in
            loop { t with machine; history = t.machine :: t.history;
                          selected = innermost machine; skip = None } (count + 1)
  in loop t 0
let execute_command t command =
  let error e = { t with reason = Command_error e } in
  let next = match command with
    | Step_into | Step_over | Step_out | Continue -> advance t command
    | Add_breakpoint b ->
      if b.index < 0 then error "negative breakpoint index" else
      { t with breakpoints = List.sort (fun a b -> compare (a.function_name,a.index) (b.function_name,b.index))
          (b :: List.filter (fun x -> x.function_name <> b.function_name || x.index <> b.index) t.breakpoints); reason = Configured }
    | Remove_breakpoint (name,index) -> { t with breakpoints = List.filter (fun b -> b.function_name <> name || b.index <> index) t.breakpoints; reason = Configured }
    | Clear_breakpoints -> { t with breakpoints = []; reason = Configured }
    | Watch (label,e) -> { t with watches = List.remove_assoc label t.watches @ [label,e]; reason = Configured }
    | Unwatch label -> { t with watches = List.remove_assoc label t.watches; reason = Configured }
    | Select_frame id -> if List.exists (fun f -> f.Machine.id = id) (Machine.frames t.machine)
        then { t with selected = Some id; reason = Selected } else error "unknown frame"
    | Set_local (name,value) -> (match t.selected with
        | None -> error "no selected frame"
        | Some id -> match Machine.set_local t.machine id name value with
          | Error e -> error e
          | Ok machine -> { t with machine; history = t.machine :: t.history;
              selected = innermost machine; reason = Modified })
    | Back -> match t.history with
      | [] -> { t with reason = No_history }
      | machine :: history -> { t with machine; history; selected = innermost machine;
          skip = None; reason = Rewound } in
  let view = inspect next in
  let next = { next with log = (command_string command ^ " => " ^ render_view view) :: t.log } in
  next, view
let transcript t = String.concat "\n" (List.rev t.log)
