module S = Set.Make(String)
module M = Map.Make(String)

type transition = { source : string; operation : string; target : string }
type protocol = { name : string; states : string list; initial : string; transitions : transition list }
type node_kind = New of string * string * string | Copy of string * string * string | Apply of string * string * string | Branch of string list | Call of string * string * string list * string | Return of string
type node = { id : string; kind : node_kind }
type procedure = { name : string; parameters : string list; locals : string list; entry : string; nodes : node list }
type program = { protocols : protocol list; procedures : procedure list; entry : string; max_depth : int }
type report = Yojson.Basic.t

let field k = function `Assoc xs -> List.assoc k xs | _ -> invalid_arg "expected object"
let str = function `String s -> s | _ -> invalid_arg "expected string"
let arr = function `List xs -> xs | _ -> invalid_arg "expected array"
let strings x = List.map str (arr x)
let program_of_json j =
  let protocol x = { name = str (field "name" x); states = strings (field "states" x); initial = str (field "initial" x); transitions = List.map (fun t -> { source = str (field "source" t); operation = str (field "operation" t); target = str (field "target" t) }) (arr (field "transitions" x)) } in
  let node x =
    let s k = str (field k x) in
    let kind = match s "kind" with
      | "new" -> New (s "dst", s "protocol", s "next")
      | "copy" -> Copy (s "dst", s "src", s "next")
      | "apply" -> Apply (s "variable", s "operation", s "next")
      | "branch" -> Branch (strings (field "successors" x))
      | "call" -> Call (s "dst", s "procedure", strings (field "arguments" x), s "next")
      | "return" -> Return (s "variable")
      | _ -> invalid_arg "unknown node kind" in
    { id = s "id"; kind } in
  let procedure x = { name = str (field "name" x); parameters = strings (field "parameters" x); locals = strings (field "locals" x); entry = str (field "entry" x); nodes = List.map node (arr (field "nodes" x)) } in
  let max_depth = match field "max_depth" j with `Int n when n >= 0 -> n | _ -> invalid_arg "max_depth must be a nonnegative integer" in
  { protocols = List.map protocol (arr (field "protocols" j)); procedures = List.map procedure (arr (field "procedures" j)); entry = str (field "entry" j); max_depth }

type value = { refs : S.t; unassigned : bool }
type env = value M.t
type site = string * string
type config = { proc : string; node : string; stack : site list }
type obj = string * string * site list
type fact = { env : env; saved : env list; heap : S.t M.t }
let bottom_value = { refs = S.empty; unassigned = false }
let unassigned = { refs = S.empty; unassigned = true }
let join_value a b = { refs = S.union a.refs b.refs; unassigned = a.unassigned || b.unassigned }
let join_map join a b = M.union (fun _ x y -> Some (join x y)) a b
let join_fact a b = { env = join_map join_value a.env b.env; saved = List.map2 (join_map join_value) a.saved b.saved; heap = join_map S.union a.heap b.heap }
let get env x = match M.find_opt x env with Some v -> v | None -> invalid_arg ("unknown variable: " ^ x)
let assoc_name name xs getname = match List.find_opt (fun x -> getname x = name) xs with Some x -> x | None -> invalid_arg ("unknown name: " ^ name)
let proc p name = assoc_name name p.procedures (fun x -> x.name)
let protocol p name = assoc_name name p.protocols (fun x -> x.name)
let node p c = assoc_name c.node (proc p c.proc).nodes (fun x -> x.id)
let site_json (p,n) = `Assoc ["procedure", `String p; "node", `String n]
let context_json xs = `List (List.map site_json xs)
let config_json c = `Assoc ["procedure", `String c.proc; "node", `String c.node; "stack", context_json c.stack]
let object_json (p,n,ctx) = `Assoc ["procedure", `String p; "node", `String n; "context", context_json ctx]
let object_key o = Yojson.Basic.to_string (object_json o)
let json_strings s = `List (List.map (fun x -> `String x) (S.elements s))
let value_json v = `Assoc ["references", json_strings v.refs; "unassigned", `Bool v.unassigned]
let env_json e = `Assoc (List.map (fun (k,v) -> k, value_json v) (M.bindings e))
let heap_json h = `Assoc (List.map (fun (k,v) -> k, json_strings v) (M.bindings h))
let fact_json f = `Assoc ["variables", env_json f.env; "suspended", `List (List.map env_json f.saved); "objects", heap_json f.heap]

let analyze p =
  if p.max_depth < 0 then invalid_arg "negative max_depth";
  let main = proc p p.entry in
  if main.parameters <> [] then invalid_arg "entry procedure must have no parameters";
  let initial_env pr = List.fold_left (fun e x -> M.add x unassigned e) M.empty (pr.parameters @ pr.locals) in
  let start = { proc = main.name; node = main.entry; stack = [] } in
  let facts = Hashtbl.create 128 and objects = Hashtbl.create 128 in
  let queue = Queue.create () in
  let add c f = match Hashtbl.find_opt facts c with
    | None -> Hashtbl.add facts c f; Queue.add c queue
    | Some old -> let merged = join_fact old f in if merged <> old then (Hashtbl.replace facts c merged; Queue.add c queue) in
  let next c n = { c with node = n } in
  let protocol_of_object key = let _,_,_,pn = Hashtbl.find objects key in protocol p pn in
  add start { env = initial_env main; saved = []; heap = M.empty };
  while not (Queue.is_empty queue) do
    let c = Queue.take queue in
    let f = Hashtbl.find facts c in
    match (node p c).kind with
    | New (dst,pn,n) ->
        let pr = protocol p pn in
        let o = (c.proc,c.node,c.stack) in let key = object_key o in
        Hashtbl.replace objects key (c.proc,c.node,c.stack,pn);
        let old = Option.value (M.find_opt key f.heap) ~default:S.empty in
        add (next c n) { f with env = M.add dst { refs = S.singleton key; unassigned = false } f.env; heap = M.add key (S.add pr.initial old) f.heap }
    | Copy (dst,src,n) -> add (next c n) { f with env = M.add dst (get f.env src) f.env }
    | Apply (v,op,n) ->
        let value = get f.env v in
        let heap = S.fold (fun key heap ->
          let states = Option.value (M.find_opt key heap) ~default:S.empty in
          let pr = protocol_of_object key in
          let states' = List.fold_left (fun acc t -> if t.operation = op && S.mem t.source states then S.add t.target acc else acc) states pr.transitions in
          M.add key states' heap) value.refs f.heap in
        add (next c n) { f with heap }
    | Branch ns -> List.iter (fun n -> add (next c n) f) ns
    | Call (_,callee,args,_) ->
        if List.length c.stack < p.max_depth then (
          let pr = proc p callee in
          let env = List.fold_left2 (fun e param arg -> M.add param (get f.env arg) e) (initial_env pr) pr.parameters args in
          add { proc = callee; node = pr.entry; stack = c.stack @ [c.proc,c.node] } { env; saved = f.env :: f.saved; heap = f.heap })
    | Return v ->
        (match List.rev c.stack, f.saved with
        | (caller,callnode)::rest, saved::tail ->
            let cc = { proc = caller; node = callnode; stack = List.rev rest } in
            (match (node p cc).kind with
             | Call (dst,_,_,n) -> add (next cc n) { env = M.add dst (get f.env v) saved; saved = tail; heap = f.heap }
             | _ -> assert false)
        | [], [] -> () | _ -> assert false)
  done;
  let configs = Hashtbl.fold (fun c _ acc -> c::acc) facts [] |> List.sort compare in
  let successors c = match (node p c).kind with
    | New (_,_,n) | Copy (_,_,n) | Apply (_,_,n) -> [next c n]
    | Branch ns -> List.map (next c) ns
    | Call (_,callee,_,_) when List.length c.stack < p.max_depth -> let pr = proc p callee in [{ proc = callee; node = pr.entry; stack = c.stack @ [c.proc,c.node] }]
    | Call _ -> []
    | Return _ -> (match List.rev c.stack with (caller,cn)::rest -> let cc = { proc = caller; node = cn; stack = List.rev rest } in (match (node p cc).kind with Call (_,_,_,n) -> [next cc n] | _ -> []) | [] -> []) in
  let predecessors = Hashtbl.create 128 and seen = Hashtbl.create 128 and q = Queue.create () in
  Hashtbl.add seen start (); Queue.add start q;
  while not (Queue.is_empty q) do
    let c = Queue.take q in
    List.sort compare (successors c) |> List.iter (fun d -> if Hashtbl.mem facts d && not (Hashtbl.mem seen d) then (Hashtbl.add seen d (); Hashtbl.add predecessors d c; Queue.add d q))
  done;
  let witness c = let rec loop c acc = match Hashtbl.find_opt predecessors c with None -> c::acc | Some prev -> loop prev (c::acc) in `List (List.map config_json (loop c [])) in
  let diagnostics = ref [] and classifications = ref [] in
  let emit c kind variable = diagnostics := `Assoc (["configuration",config_json c; "kind",`String kind; "witness",witness c] @ (match variable with None -> [] | Some v -> ["variable",`String v])) :: !diagnostics in
  List.iter (fun c ->
    let f = Hashtbl.find facts c in
    let read v = if (get f.env v).unassigned then emit c "unassigned_read" (Some v) in
    match (node p c).kind with
    | Copy (_,v,_) | Return v -> read v
    | Call (_,_,args,_) -> List.iter read args; if List.length c.stack >= p.max_depth then emit c "depth_limit" None
    | Apply (v,op,_) ->
        read v;
        let yes = ref false and no = ref false in
        S.iter (fun key -> let states = Option.value (M.find_opt key f.heap) ~default:S.empty in let pr = protocol_of_object key in S.iter (fun state -> if List.exists (fun t -> t.source = state && t.operation = op) pr.transitions then yes := true else no := true) states) (get f.env v).refs;
        if !yes || !no then (let status = if !yes && !no then "partially_allowed" else if !yes then "allowed" else "disallowed" in classifications := `Assoc ["configuration",config_json c; "operation",`String op; "status",`String status] :: !classifications; if !no then emit c status (Some v))
    | _ -> ()) configs;
  let aggregated = Hashtbl.create 64 in
  List.iter (fun c -> let f = Hashtbl.find facts c in let key = c.proc,c.node in match Hashtbl.find_opt aggregated key with None -> Hashtbl.add aggregated key (f.env,f.heap) | Some (e,h) -> Hashtbl.replace aggregated key (join_map join_value e f.env, join_map S.union h f.heap)) configs;
  let aggregate = Hashtbl.fold (fun (pr,n) (e,h) acc -> ((pr,n), `Assoc ["procedure",`String pr; "node",`String n; "variables",env_json e; "objects",heap_json h])::acc) aggregated [] |> List.sort (fun (a,_) (b,_) -> compare a b) |> List.map snd in
  let object_table = Hashtbl.fold (fun key (pr,n,ctx,pn) acc -> (key, `Assoc ["id",`String key; "site", object_json (pr,n,ctx); "protocol",`String pn])::acc) objects [] |> List.sort (fun (a,_) (b,_) -> String.compare a b) |> List.map snd in
  `Assoc ["configurations", `List (List.map (fun c -> `Assoc ["configuration",config_json c; "fact",fact_json (Hashtbl.find facts c)]) configs); "aggregated", `List aggregate; "objects", `List object_table; "classifications", `List (List.rev !classifications); "diagnostics", `List (List.rev !diagnostics)]
