type error_kind =
  | Syntax_error of string
  | Duplicate_name of { scope : string; name : string }
  | Unknown_reference of { scope : string; name : string }
  | Invalid_capacity of string
  | Invalid_initial_count of { process : string; count : int }
  | Invalid_limit of int
  | Repeated_goal_process of string

type error = { offset : int option; kind : error_kind }

let string_of_error e =
  let message = match e.kind with
    | Syntax_error s -> "syntax error: " ^ s
    | Duplicate_name {scope; name} -> "duplicate name " ^ name ^ " in " ^ scope
    | Unknown_reference {scope; name} -> "unknown reference " ^ name ^ " in " ^ scope
    | Invalid_capacity s -> "invalid capacity: " ^ s
    | Invalid_initial_count {process; count} ->
        Printf.sprintf "process %s has %d initial states (expected one)" process count
    | Invalid_limit n -> Printf.sprintf "invalid configuration limit: %d" n
    | Repeated_goal_process p -> "repeated goal process: " ^ p
  in
  match e.offset with
  | None -> message
  | Some n -> Printf.sprintf "offset %d: %s" n message

exception Error of error
let fail ?offset kind = raise (Error {offset; kind})

type goal = { process_states : (string * string) list; empty_channels : string list }
type action = Tau | Send of string * string | Recv of string * string

type configuration = {
  id : int;
  states : (string * string) list;
  channels : (string * string list) list;
}
type edge = {
  source : int; target : int; process : string;
  transition_index : int; action : action;
}
type path = { configurations : configuration list; steps : edge list }
type search_result = Found of path | Absent | Unknown
type classification = {
  configuration : configuration;
  completion : bool; deadlock : bool; satisfies_goal : bool;
}
type exploration_status = Complete | Interrupted
type report = {
  configurations : classification list; edges : edge list;
  status : exploration_status;
  completion : search_result; deadlock : search_result; goal : search_result;
}

type local_state = { sname : string; initial : bool; final : bool }
type operation = Internal | Put of int * string | Take of int * string
type transition = { src : int; dst : int; op : operation; label : action }
type process_def = {
  pname : string; locals : local_state array; start : int;
  transitions : transition array;
}
type channel_def = { cname : string; capacity : int }
type model = { processes : process_def array; channels_def : channel_def array }

type token_kind = Word of string | Number of string | Symbol of string | Eof
type token = { kind : token_kind; pos : int }
let reserved = ["channel"; "capacity"; "process"; "state"; "initial";
                "final"; "step"; "tau"; "send"; "recv"]
let lower c = c >= 'a' && c <= 'z'
let digit c = c >= '0' && c <= '9'
let continuation c = lower c || digit c || c = '_'

let lex text =
  let n = String.length text in
  let rec span pred i = if i < n && pred text.[i] then span pred (i+1) else i in
  let rec loop i acc =
    if i = n then Array.of_list (List.rev ({kind=Eof; pos=n} :: acc))
    else match text.[i] with
    | ' ' | '\t' | '\r' | '\n' -> loop (i+1) acc
    | c when lower c ->
        let j = span continuation (i+1) in
        loop j ({kind=Word (String.sub text i (j-i)); pos=i} :: acc)
    | '-' when i+1 < n && text.[i+1] = '>' ->
        loop (i+2) ({kind=Symbol "->"; pos=i} :: acc)
    | c when digit c || (c = '-' && i+1 < n && digit text.[i+1]) ->
        let j = span digit (i+1) in
        loop j ({kind=Number (String.sub text i (j-i)); pos=i} :: acc)
    | ('{' | '}' | ';' | ':') as c ->
        loop (i+1) ({kind=Symbol (String.make 1 c); pos=i} :: acc)
    | c -> fail ~offset:i (Syntax_error (Printf.sprintf "unexpected character %C" c))
  in loop 0 []

type raw_state = { rs : local_state; spos : int }
type raw_step = { from_name : string * int; to_name : string * int;
                  raw_action : action; channel_pos : int }
type raw_process = { name : string; ppos : int;
                     raw_states : raw_state list; raw_steps : raw_step list }

let parse source =
  try
    let tokens = lex source in
    let cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let advance () = let t = peek () in incr cursor; t in
    let syntax message = fail ~offset:(peek ()).pos (Syntax_error message) in
    let expect k = if (peek ()).kind = k then ignore (advance ())
                   else syntax "unexpected token" in
    let word w = expect (Word w) in
    let symbol s = expect (Symbol s) in
    let ident () = match peek () with
      | {kind=Word s; pos} when not (List.mem s reserved) ->
          ignore (advance ()); (s,pos)
      | _ -> syntax "expected identifier"
    in
    let channels = ref [] and raw_processes = ref [] in
    let channel_names = Hashtbl.create 16 and process_names = Hashtbl.create 16 in
    let unique table scope (name,pos) =
      if Hashtbl.mem table name then fail ~offset:pos (Duplicate_name {scope; name});
      Hashtbl.add table name ()
    in
    while (peek ()).kind = Word "channel" do
      word "channel";
      let ((name,_) as located) = ident () in
      unique channel_names "channels" located;
      word "capacity";
      let t = peek () in
      let capacity = match t.kind with
        | Number s ->
            ignore (advance ());
            (match int_of_string_opt s with
             | Some n when n > 0 -> n
             | _ -> fail ~offset:t.pos (Invalid_capacity s))
        | _ -> syntax "expected integer capacity"
      in
      symbol ";";
      channels := {cname=name; capacity} :: !channels
    done;
    while (peek ()).kind = Word "process" do
      word "process";
      let ((name,ppos) as located) = ident () in
      unique process_names "processes" located;
      symbol "{";
      let states = ref [] and steps = ref [] in
      let state_names = Hashtbl.create 16 in
      while (peek ()).kind = Word "state" do
        word "state";
        let ((sname,spos) as located) = ident () in
        unique state_names ("states of " ^ name) located;
        let initial = (peek ()).kind = Word "initial" in
        if initial then word "initial";
        let final = (peek ()).kind = Word "final" in
        if final then word "final";
        symbol ";";
        states := {rs={sname; initial; final}; spos} :: !states
      done;
      if !states = [] then syntax "expected at least one state";
      while (peek ()).kind = Word "step" do
        word "step";
        let from_name = ident () in
        symbol "->";
        let to_name = ident () in
        symbol ":";
        let raw_action, channel_pos = match peek () with
          | {kind=Word "tau"; pos} -> word "tau"; (Tau,pos)
          | {kind=Word ("send" as verb); _}
          | {kind=Word ("recv" as verb); _} ->
              word verb;
              let ch,pos = ident () in
              let msg,_ = ident () in
              ((if verb = "send" then Send (ch,msg) else Recv (ch,msg)),pos)
          | _ -> syntax "expected tau, send or recv"
        in
        symbol ";";
        steps := {from_name; to_name; raw_action; channel_pos} :: !steps
      done;
      symbol "}";
      raw_processes := {name; ppos; raw_states=List.rev !states;
                        raw_steps=List.rev !steps} :: !raw_processes
    done;
    if !raw_processes = [] then syntax "expected at least one process";
    expect Eof;
    let channels_def = Array.of_list (List.rev !channels) in
    let channel_indices = Hashtbl.create 16 in
    Array.iteri (fun i c -> Hashtbl.add channel_indices c.cname i) channels_def;
    let processes = List.rev !raw_processes |> List.map (fun p ->
      let locals = Array.of_list (List.map (fun s -> s.rs) p.raw_states) in
      let count = Array.fold_left (fun n s -> if s.initial then n+1 else n) 0 locals in
      if count <> 1 then fail ~offset:p.ppos
        (Invalid_initial_count {process=p.name; count});
      let indices = Hashtbl.create 16 and start = ref 0 in
      Array.iteri (fun i s -> Hashtbl.add indices s.sname i;
                             if s.initial then start := i) locals;
      let state_index (name,pos) = match Hashtbl.find_opt indices name with
        | Some i -> i
        | None -> fail ~offset:pos (Unknown_reference {scope="states of " ^ p.name; name})
      in
      let transitions = List.map (fun t ->
        let src = state_index t.from_name in
        let dst = state_index t.to_name in
        let channel name = match Hashtbl.find_opt channel_indices name with
          | Some i -> i
          | None -> fail ~offset:t.channel_pos (Unknown_reference {scope="channels"; name})
        in
        let op = match t.raw_action with
          | Tau -> Internal
          | Send (c,m) -> Put (channel c,m)
          | Recv (c,m) -> Take (channel c,m)
        in {src; dst; op; label=t.raw_action}) p.raw_steps |> Array.of_list
      in {pname=p.name; locals; start= !start; transitions}) |> Array.of_list
    in Ok {processes; channels_def}
  with Error e -> Error e

(* Keys are immutable after construction. Array copies are made for every step. *)
type key = int array * string list array
type successor = { next : key; owner : int; local_index : int; label : action }
type node = { public : configuration; key : key; enabled : successor list }

let explore model ~goal ~max_configurations =
  try
    if max_configurations <= 0 then fail (Invalid_limit max_configurations);
    let find_index scope name get array =
      let rec loop i =
        if i = Array.length array then fail (Unknown_reference {scope; name})
        else if get array.(i) = name then i else loop (i+1)
      in loop 0
    in
    let seen_goal = Hashtbl.create 16 in
    let constraints = List.map (fun (p,s) ->
      if Hashtbl.mem seen_goal p then fail (Repeated_goal_process p);
      Hashtbl.add seen_goal p ();
      let pi = find_index "goal processes" p (fun p -> p.pname) model.processes in
      let si = find_index ("goal states of " ^ p) s (fun s -> s.sname)
          model.processes.(pi).locals in
      pi,si) goal.process_states
    in
    let empty_indices = List.map (fun c ->
      find_index "goal channels" c (fun c -> c.cname) model.channels_def)
        goal.empty_channels in
    let successors (states,queues) =
      let result = ref [] in
      Array.iteri (fun pi p ->
        Array.iteri (fun ti t ->
          if states.(pi) = t.src then begin
            let changed = match t.op with
              | Internal -> Some queues
              | Put (ci,msg) ->
                  if List.length queues.(ci) >= model.channels_def.(ci).capacity
                  then None
                  else let q = Array.copy queues in
                       q.(ci) <- queues.(ci) @ [msg]; Some q
              | Take (ci,msg) ->
                  (match queues.(ci) with
                   | head :: tail when head = msg ->
                       let q = Array.copy queues in q.(ci) <- tail; Some q
                   | _ -> None)
            in
            match changed with
            | None -> ()
            | Some queues' ->
                let states' = Array.copy states in
                states'.(pi) <- t.dst;
                result := {next=(states',queues'); owner=pi;
                           local_index=ti; label=t.label} :: !result
          end) p.transitions) model.processes;
      List.rev !result
    in
    let ids = Hashtbl.create 128 in
    let nodes = Hashtbl.create 128 in
    let predecessors = Hashtbl.create 128 in
    let pending = Queue.create () in
    let classifications = ref [] and edges = ref [] in
    let count = ref 0 in
    let first_completion = ref None and first_deadlock = ref None
    and first_goal = ref None in
    let mark first id yes = if yes && !first = None then first := Some id in
    let discover ((states,queues) as key) =
      let id = !count in incr count;
      let public = {
        id;
        states=Array.to_list (Array.mapi (fun i s ->
          let p = model.processes.(i) in p.pname,p.locals.(s).sname) states);
        channels=Array.to_list (Array.mapi (fun i q -> model.channels_def.(i).cname,q) queues)
      } in
      let enabled = successors key in
      let completion =
        Array.for_all (fun q -> q = []) queues &&
        Array.for_all Fun.id (Array.mapi (fun i s -> model.processes.(i).locals.(s).final) states)
      in
      let deadlock = enabled = [] && not completion in
      let satisfies_goal =
        List.for_all (fun (pi,si) -> states.(pi) = si) constraints &&
        List.for_all (fun ci -> queues.(ci) = []) empty_indices
      in
      Hashtbl.add ids key id;
      Hashtbl.add nodes id {public; key; enabled};
      classifications := {configuration=public; completion; deadlock; satisfies_goal}
                         :: !classifications;
      mark first_completion id completion;
      mark first_deadlock id deadlock;
      mark first_goal id satisfies_goal;
      Queue.add id pending;
      id
    in
    ignore (discover (Array.map (fun p -> p.start) model.processes,
                      Array.make (Array.length model.channels_def) []));
    let interrupted = ref false in
    while not !interrupted && not (Queue.is_empty pending) do
      let source = Queue.take pending in
      let node = Hashtbl.find nodes source in
      let rec visit = function
        | [] -> ()
        | s :: rest ->
            let known = Hashtbl.find_opt ids s.next in
            if known = None && !count = max_configurations then interrupted := true
            else begin
              let target = match known with Some id -> id | None -> discover s.next in
              let edge = {source; target; process=model.processes.(s.owner).pname;
                          transition_index=s.local_index; action=s.label} in
              edges := edge :: !edges;
              if known = None then Hashtbl.add predecessors target edge;
              visit rest
            end
      in visit node.enabled
    done;
    let path id =
      let rec build current configurations steps =
        let c = (Hashtbl.find nodes current).public in
        if current = 0 then {configurations=c :: configurations; steps}
        else let e = Hashtbl.find predecessors current in
             build e.source (c :: configurations) (e :: steps)
      in build id [] []
    in
    let search first = match !first with
      | Some id -> Found (path id)
      | None -> if !interrupted then Unknown else Absent
    in
    Ok {configurations=List.rev !classifications; edges=List.rev !edges;
        status=(if !interrupted then Interrupted else Complete);
        completion=search first_completion; deadlock=search first_deadlock;
        goal=search first_goal}
  with Error e -> Error e
