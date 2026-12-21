open Machine

type breakpoint = { func : string; pc : int; condition : expr option }
type command = Add_breakpoint of breakpoint | Remove_breakpoint of string * int | Step_into | Step_over | Step_out | Continue | Back | Select_frame of int | Watch of string * expr | Unwatch of string | Set_variable of string * int
type observation = { label : string; value : (int, string) result }
type view = { machine : state; selected : int option; observations : observation list; reason : string }
type t = { mutable machine : state; mutable history : state list; mutable selected : int option; mutable breaks : breakpoint list; mutable watches : (string * expr) list; mutable skip : (int * string * int) option; mutable reason : string }

let top s = match s.stack with [] -> None | f :: _ -> Some f.id
let create p entry args = let machine = Machine.create p entry args in { machine; history = []; selected = top machine; breaks = []; watches = []; skip = None; reason = "creato" }
let selected_frame t = match t.selected with None -> None | Some id -> List.find_opt (fun (f : frame) -> f.id = id) t.machine.stack
let inspect t =
  let observations = List.map (fun (label,e) -> { label; value = match selected_frame t with None -> Error "nessun frame selezionato" | Some f -> eval f e }) t.watches in
  { machine = t.machine; selected = t.selected; observations; reason = t.reason }
let reset_selection t = t.selected <- top t.machine
let record t next = t.history <- t.machine :: t.history; t.machine <- next; reset_selection t; t.skip <- None
let location_key s = match s.stack with [] -> None | f :: _ -> Some (f.id, f.func, f.pc)
let breakpoint t = match t.machine.stack with
  | [] -> Ok false
  | f :: _ ->
    let rec check = function
      | [] -> Ok false
      | b :: bs when b.func = f.func && b.pc = f.pc ->
          (match b.condition with None -> Ok true | Some e -> match eval f e with Error e -> Error e | Ok n -> if n <> 0 then Ok true else check bs)
      | _ :: bs -> check bs
    in check t.breaks

let run t limit command =
  if limit <= 0 then t.reason <- "errore comando: limite non positivo"
  else match t.machine.status with
  | Terminated -> t.reason <- "gia terminato"
  | Error e -> t.reason <- "errore macchina: " ^ e
  | Ready | Suspended ->
    let start_id = top t.machine in
    let is_call = match instruction t.machine with Ok (Call _) -> true | _ -> false in
    let count = ref 0 in
    let done_ = ref false in
    let objective () = match command with
      | Step_into -> !count >= 1
      | Step_over -> !count >= 1 && (not is_call || top t.machine = start_id)
      | Step_out -> !count >= 1 && not (List.exists (fun (f : frame) -> Some f.id = start_id) t.machine.stack)
      | _ -> false
    in
    while not !done_ do
      match t.machine.status with
      | Terminated -> t.reason <- "terminato"; done_ := true
      | Error e -> t.reason <- "errore macchina: " ^ e; done_ := true
      | Ready | Suspended ->
        if objective () then (t.reason <- "passo completato"; done_ := true)
        else if !count >= limit then (t.reason <- Printf.sprintf "limite: %d istruzioni" !count; done_ := true)
        else
          let key = location_key t.machine in
          let skip = t.skip <> None && t.skip = key in
          t.skip <- None;
          let bp = if skip then Ok false else breakpoint t in
          match bp with
          | Error e -> t.reason <- "errore condizione breakpoint: " ^ e; done_ := true
          | Ok true -> t.skip <- key; t.reason <- "breakpoint"; done_ := true
          | Ok false ->
            let next = Machine.step t.machine in
            record t next; incr count
    done

let execute_command t ~limit command =
  (match command with
  | Add_breakpoint b -> t.breaks <- List.filter (fun x -> x.func <> b.func || x.pc <> b.pc) t.breaks @ [b]; t.reason <- "breakpoint aggiunto"
  | Remove_breakpoint (f,p) -> t.breaks <- List.filter (fun x -> x.func <> f || x.pc <> p) t.breaks; t.reason <- "breakpoint rimosso"
  | Watch (label,e) -> t.watches <- List.filter (fun (x,_) -> x <> label) t.watches @ [label,e]; t.reason <- "osservazione aggiunta"
  | Unwatch label -> t.watches <- List.filter (fun (x,_) -> x <> label) t.watches; t.reason <- "osservazione rimossa"
  | Select_frame n -> (match List.nth_opt t.machine.stack n with None -> t.reason <- "errore comando: frame assente" | Some f -> t.selected <- Some f.id; t.reason <- "frame selezionato")
  | Set_variable (name,value) ->
      (match t.machine.status, t.selected with
       | Suspended, Some id -> (match Machine.set_local t.machine id name value with Error e -> t.reason <- "errore comando: " ^ e | Ok s -> record t s; t.reason <- "variabile modificata")
       | _ -> t.reason <- "errore comando: macchina non sospesa o frame assente")
  | Back -> (match t.history with [] -> t.reason <- "cronologia vuota" | s :: rest -> t.history <- rest; t.machine <- s; reset_selection t; t.skip <- None; t.reason <- "indietro")
  | Step_into | Step_over | Step_out | Continue -> run t limit command);
  inspect t

let rec string_of_expr = function
  | Int n -> string_of_int n | Var x -> x
  | Add (a,b) -> expr_bin "+" a b | Sub (a,b) -> expr_bin "-" a b | Mul (a,b) -> expr_bin "*" a b | Eq (a,b) -> expr_bin "=" a b | Lt (a,b) -> expr_bin "<" a b
and expr_bin op a b = "(" ^ string_of_expr a ^ op ^ string_of_expr b ^ ")"
let string_of_command = function
  | Add_breakpoint b -> Printf.sprintf "break %s:%d%s" b.func b.pc (match b.condition with None -> "" | Some e -> " if " ^ string_of_expr e)
  | Remove_breakpoint (f,p) -> Printf.sprintf "unbreak %s:%d" f p
  | Step_into -> "step_into" | Step_over -> "step_over" | Step_out -> "step_out" | Continue -> "continue" | Back -> "back"
  | Select_frame n -> Printf.sprintf "select %d" n
  | Watch (n,e) -> "watch " ^ n ^ "=" ^ string_of_expr e
  | Unwatch n -> "unwatch " ^ n
  | Set_variable (n,v) -> Printf.sprintf "set %s=%d" n v
let string_of_view v =
  let status = match v.machine.status with Ready -> "pronto" | Suspended -> "sospeso" | Terminated -> "terminato" | Error e -> "errore(" ^ e ^ ")" in
  let frames = List.map (fun (f : frame) ->
    let vars = List.sort compare f.locals |> List.map (fun (n,v) -> n ^ "=" ^ string_of_int v) |> String.concat "," in
    Printf.sprintf "#%d %s:%d{%s}%s" f.id f.func f.pc vars (if v.selected = Some f.id then "*" else "")) v.machine.stack |> String.concat ";" in
  let output = String.concat "," (List.map string_of_int v.machine.output) in
  let obs = List.map (fun o -> o.label ^ "=" ^ (match o.value with Ok n -> string_of_int n | Error e -> "errore(" ^ e ^ ")")) v.observations |> String.concat "," in
  Printf.sprintf "stato=%s motivo=%s stack=[%s] output=[%s] watch=[%s]" status v.reason frames output obs
