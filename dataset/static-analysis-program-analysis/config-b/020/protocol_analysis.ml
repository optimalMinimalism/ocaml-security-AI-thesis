type transition = { source : string; operation : string; target : string }
type protocol = { name : string; states : string list; initial : string; transitions : transition list }
type node_kind = New of string * string * string | Copy of string * string * string | Apply of string * string * string | Branch of string list | Call of string * string * string list * string | Return of string
type node = { id : string; kind : node_kind }
type procedure = { name : string; params : string list; locals : string list; entry : string; nodes : node list }
type program = { protocols : protocol list; procedures : procedure list; entry : string; max_depth : int }
type report = Yojson.Basic.t
module S = Set.Make(String)
module M = Map.Make(String)
let str = function `String s -> s | _ -> invalid_arg "expected string"
let arr = function `List xs -> xs | _ -> invalid_arg "expected array"
let field k = function `Assoc xs -> (match List.assoc_opt k xs with Some x -> x | None -> invalid_arg ("missing " ^ k)) | _ -> invalid_arg "expected object"
let strings j = List.map str (arr j)
let program_of_json j =
  let protocols = List.map (fun x -> { name = str (field "name" x); states = strings (field "states" x); initial = str (field "initial" x); transitions = List.map (fun t -> { source = str (field "source" t); operation = str (field "operation" t); target = str (field "target" t) }) (arr (field "transitions" x)) }) (arr (field "protocols" j)) in
  let procedures = List.map (fun x ->
    let nodes = List.map (fun n ->
      let get k = str (field k n) in
      let kind = match get "kind" with
      | "new" -> New (get "dst", get "protocol", get "next")
      | "copy" -> Copy (get "dst", get "src", get "next")
      | "apply" -> Apply (get "variable", get "operation", get "next")
      | "branch" -> Branch (strings (field "successors" n))
      | "call" -> Call (get "dst", get "procedure", strings (field "arguments" n), get "next")
      | "return" -> Return (get "variable")
      | _ -> invalid_arg "unknown node kind" in
      { id = get "id"; kind }) (arr (field "nodes" x)) in
    { name = str (field "name" x); params = strings (field "params" x); locals = strings (field "locals" x); entry = str (field "entry" x); nodes }) (arr (field "procedures" j)) in
  let max_depth = match field "max_depth" j with `Int n when n >= 0 -> n | _ -> invalid_arg "max_depth must be nonnegative" in
  { protocols; procedures; entry = str (field "entry" j); max_depth }

type site = string * string
type config = { proc : string; node : string; stack : site list }
type value = { refs : S.t; unassigned : bool }
type env = value M.t
type object_info = { protocol : string; states : S.t }
type fact = { env : env; saved : env list; objects : object_info M.t }
let unassigned = { refs = S.empty; unassigned = true }
let join_value a b = { refs = S.union a.refs b.refs; unassigned = a.unassigned || b.unassigned }
let join_env a b = M.union (fun _ x y -> Some (join_value x y)) a b
let join_objects a b = M.union (fun _ x y -> if x.protocol <> y.protocol then failwith "inconsistent object protocol" else Some { x with states = S.union x.states y.states }) a b
let join_fact a b = { env = join_env a.env b.env; saved = List.map2 join_env a.saved b.saved; objects = join_objects a.objects b.objects }
let find_value e v = match M.find_opt v e with Some x -> x | None -> invalid_arg ("unknown variable: " ^ v)
let json_string s = `String s
let json_strings xs = `List (List.map json_string xs)
let site_json (p,n) = `Assoc ["procedure", `String p; "node", `String n]
let config_json c = `Assoc ["procedure", `String c.proc; "node", `String c.node; "stack", `List (List.map site_json c.stack)]
(* JSON encoding makes allocation identifiers unambiguous even when names contain punctuation. *)
let object_id c = Yojson.Basic.to_string (`Assoc ["procedure", `String c.proc; "node", `String c.node; "stack", `List (List.map site_json c.stack)])
let value_json v = `Assoc ["references", json_strings (S.elements v.refs); "unassigned", `Bool v.unassigned]
let env_json e = `Assoc (List.map (fun (k,v) -> k, value_json v) (M.bindings e))
let objects_json m = `Assoc (List.map (fun (k,v) -> k, `Assoc ["protocol", `String v.protocol; "states", json_strings (S.elements v.states)]) (M.bindings m))
let fact_fields f = ["variables", env_json f.env; "saved", `List (List.map env_json f.saved); "objects", objects_json f.objects]
let assoc_find what name xs get = match List.find_opt (fun x -> get x = name) xs with Some x -> x | None -> invalid_arg ("unknown " ^ what ^ ": " ^ name)
let analyze program =
  if program.max_depth < 0 then invalid_arg "max_depth must be nonnegative";
  let proc name = assoc_find "procedure" name program.procedures (fun (x:procedure) -> x.name) in
  let protocol name = assoc_find "protocol" name program.protocols (fun (x:protocol) -> x.name) in
  let node p n = assoc_find "node" n (proc p).nodes (fun (x:node) -> x.id) in
  let initial_proc = proc program.entry in
  if initial_proc.params <> [] then invalid_arg "entry procedure must not have parameters";
  let empty_env p = List.fold_left (fun e v -> M.add v unassigned e) M.empty (p.params @ p.locals) in
  let initial = { proc = program.entry; node = initial_proc.entry; stack = [] } in
  let facts : (config, fact) Hashtbl.t = Hashtbl.create 128 in
  let predecessors : (config, config) Hashtbl.t = Hashtbl.create 128 in
  let queue = Queue.create () in
  Hashtbl.add facts initial { env = empty_env initial_proc; saved = []; objects = M.empty };
  Queue.add initial queue;
  let propagate from dest f =
    match Hashtbl.find_opt facts dest with
    | None -> Hashtbl.add facts dest f; Hashtbl.add predecessors dest from; Queue.add dest queue
    | Some old -> let combined = join_fact old f in if combined <> old then (Hashtbl.replace facts dest combined; Queue.add dest queue) in
  let transitions proto state op = List.fold_left (fun acc t -> if t.source = state && t.operation = op then S.add t.target acc else acc) S.empty proto.transitions in
  while not (Queue.is_empty queue) do
    let c = Queue.take queue in
    let f = Hashtbl.find facts c in
    let next n f = propagate c { c with node = n } f in
    match (node c.proc c.node).kind with
    | New (dst,p,n) ->
        let proto = protocol p in
        let id = object_id c in
        let states = match M.find_opt id f.objects with None -> S.singleton proto.initial | Some o -> S.add proto.initial o.states in
        let objects = M.add id { protocol = p; states } f.objects in
        next n { f with env = M.add dst { refs = S.singleton id; unassigned = false } f.env; objects }
    | Copy (dst,src,n) -> next n { f with env = M.add dst (find_value f.env src) f.env }
    | Apply (v,op,n) ->
        let value = find_value f.env v in
        let objects = S.fold (fun id objects -> match M.find_opt id objects with
          | None -> objects
          | Some o -> let proto = protocol o.protocol in
              let states = S.fold (fun s acc -> S.union acc (transitions proto s op)) o.states o.states in
              M.add id { o with states } objects) value.refs f.objects in
        next n { f with objects }
    | Branch ns -> List.iter (fun n -> next n f) ns
    | Call (_,p,args,_) ->
        if List.length c.stack < program.max_depth then (
          let callee = proc p in
          if List.length args <> List.length callee.params then invalid_arg "call arity mismatch";
          let env = List.fold_left2 (fun e param arg -> M.add param (find_value f.env arg) e) (empty_env callee) callee.params args in
          propagate c { proc = p; node = callee.entry; stack = c.stack @ [c.proc,c.node] } { env; saved = f.saved @ [f.env]; objects = f.objects })
    | Return v ->
        (match List.rev c.stack, List.rev f.saved with
        | [], [] -> ()
        | (caller,site)::rest, saved::saved_rest ->
            (match (node caller site).kind with
            | Call (dst,_,_,continuation) ->
                let env = M.add dst (find_value f.env v) saved in
                propagate c { proc = caller; node = continuation; stack = List.rev rest } { env; saved = List.rev saved_rest; objects = f.objects }
            | _ -> failwith "invalid call stack")
        | _ -> failwith "invalid saved stack")
  done;
  let configs = Hashtbl.fold (fun c _ xs -> c::xs) facts [] |> List.sort compare in
  let witness c =
    let rec loop c acc = if c = initial then initial::acc else match Hashtbl.find_opt predecessors c with None -> c::acc | Some p -> loop p (c::acc) in
    `List (List.map config_json (loop c [])) in
  let classification f v op =
    let yes = ref false and no = ref false in
    S.iter (fun id -> match M.find_opt id f.objects with None -> () | Some o ->
      let proto = protocol o.protocol in
      S.iter (fun state -> if S.is_empty (transitions proto state op) then no := true else yes := true) o.states) (find_value f.env v).refs;
    match !yes, !no with false,false -> None | true,false -> Some "allowed" | false,true -> Some "disallowed" | true,true -> Some "partially_allowed" in
  let classifications = ref [] and diagnostics = ref [] in
  let diag c kind variable = diagnostics := `Assoc (["kind", `String kind; "configuration", config_json c; "witness", witness c] @ (match variable with None -> [] | Some v -> ["variable", `String v])) :: !diagnostics in
  List.iter (fun c ->
    let f = Hashtbl.find facts c in
    let read v = if (find_value f.env v).unassigned then diag c "unassigned_read" (Some v) in
    match (node c.proc c.node).kind with
    | Copy (_,v,_) -> read v
    | Apply (v,op,_) -> read v; (match classification f v op with None -> () | Some status ->
        classifications := `Assoc ["configuration", config_json c; "variable", `String v; "operation", `String op; "classification", `String status] :: !classifications;
        if status <> "allowed" then diag c (if status = "disallowed" then "operation_disallowed" else "operation_partially_allowed") (Some v))
    | Call (_,_,args,_) -> List.iter read args; if List.length c.stack >= program.max_depth then diag c "depth_limit" None
    | Return v -> read v
    | New _ | Branch _ -> ()) configs;
  let aggregated = List.fold_left (fun m c ->
    let key = c.proc,c.node in
    let f = Hashtbl.find facts c in
    let previous = match List.assoc_opt key m with None -> None | Some x -> Some x in
    let v = match previous with None -> (f.env,f.objects) | Some (env,objects) -> (join_env env f.env, join_objects objects f.objects) in
    (key,v)::List.remove_assoc key m) [] configs |> List.sort compare in
  `Assoc [
    "configurations", `List (List.map (fun c -> let f = Hashtbl.find facts c in `Assoc (("configuration", config_json c) :: fact_fields f)) configs);
    "aggregated", `List (List.map (fun ((p,n),(env,objects)) -> `Assoc ["procedure", `String p; "node", `String n; "variables", env_json env; "objects", objects_json objects]) aggregated);
    "operations", `List (List.rev !classifications);
    "diagnostics", `List (List.rev !diagnostics)]
