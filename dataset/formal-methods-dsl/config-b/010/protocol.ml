type error = { offset : int option; kind : string; detail : string }
type action = Tau | Send of string * string | Recv of string * string
type transition = { src : string; dst : string; action : action; pos : int }
type local_state = { name : string; initial : bool; final : bool; pos : int }
type process_def = { name : string; states : local_state list; transitions : transition list; pos : int }
type channel = { name : string; capacity : int; pos : int }
type model = { channels : channel list; processes : process_def list }
type goal = { states : (string * string) list; empty_channels : string list }
type configuration = { id : int; states : (string * string) list; queues : (string * string list) list; completion : bool; deadlock : bool; matches_goal : bool }
type step = { process : string; transition : int }
type edge = { source : int; target : int; step : step }
type path = { configurations : int list; steps : step list }
type search_result = Found of path | Absent | Unknown
type exploration_status = Complete | Interrupted
type report = { configurations : configuration list; edges : edge list; status : exploration_status; completion : search_result; deadlock : search_result; goal : search_result }
exception Error of error
let fail ?offset kind detail = raise (Error { offset; kind; detail })
type token = { text : string; offset : int }
let reserved = ["channel"; "capacity"; "process"; "state"; "initial"; "final"; "step"; "tau"; "send"; "recv"]
let lex s =
  let n = String.length s in
  let lower c = c >= 'a' && c <= 'z' in
  let digit c = c >= '0' && c <= '9' in
  let rec scan i acc =
    if i = n then List.rev ({text="<eof>"; offset=n} :: acc)
    else match s.[i] with
    | ' ' | '\t' | '\r' | '\n' -> scan (i+1) acc
    | '{' | '}' | ';' | ':' as c -> scan (i+1) ({text=String.make 1 c; offset=i}::acc)
    | '-' when i+1 < n && s.[i+1] = '>' -> scan (i+2) ({text="->"; offset=i}::acc)
    | c when lower c ->
        let j = ref (i+1) in
        while !j < n && (lower s.[!j] || digit s.[!j] || s.[!j] = '_') do incr j done;
        scan !j ({text=String.sub s i (!j-i); offset=i}::acc)
    | c when digit c || (c = '-' && i+1 < n && digit s.[i+1]) ->
        let j = ref (i+1) in
        while !j < n && digit s.[!j] do incr j done;
        scan !j ({text=String.sub s i (!j-i); offset=i}::acc)
    | _ -> fail ~offset:i "syntax" "invalid character"
  in scan 0 []
let parse source =
  try
    let tokens = Array.of_list (lex source) in
    let cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let take () = let t = peek () in if t.text <> "<eof>" then incr cursor; t in
    let expect text = let t = take () in if t.text <> text then fail ~offset:t.offset "syntax" ("expected " ^ text) in
    let ident () =
      let t = take () in
      if String.length t.text = 0 || t.text.[0] < 'a' || t.text.[0] > 'z' || List.mem t.text reserved then
        fail ~offset:t.offset "syntax" "expected identifier";
      t
    in
    let unique kind entries =
      let seen = Hashtbl.create 16 in
      List.iter (fun (name, pos) -> if Hasbl.mem seen name then fail ~offset:pos "duplicate" (kind ^ " " ^ name) else Hashtbl.add seen name ()) entries
    in
    let channels = ref [] in
    while (peek ()).text = "channel" do
      expect "channel"; let name = ident () in expect "capacity";
      let cap = take () in
      let capacity = match int_of_string_opt cap.text with Some n -> n | None -> fail ~offset:cap.offset "syntax" "expected integer capacity" in
      if capacity <= 0 then fail ~offset:cap.offset "capacity" "capacity must be positive";
      expect ";";
      channels := { name=name.text; capacity; pos=name.offset } :: !channels
    done;
    let channels = List.rev !channels in
    unique "channel" (List.map (fun (c:channel) -> c.name,c.pos) channels);
    let processes = ref [] in
    while (peek ()).text = "process" do
      expect "process"; let name = ident () in expect "{";
      let states = ref [] in
      while (peek ()).text = "state" do
        expect "state"; let st = ident () in
        let initial = if (peek ()).text = "initial" then (expect "initial"; true) else false in
        let final = if (peek ()).text = "final" then (expect "final"; true) else false in
        expect ";"; states := {name=st.text; initial; final; pos=st.offset} :: !states
      done;
      let states = List.rev !states in
      if states = [] then fail ~offset:(peek ()).offset "syntax" "expected state";
      unique "state" (List.map (fun (s:local_state) -> s.name,s.pos) states);
      if List.length (List.filter (fun (s:local_state) -> s.initial) states) <> 1 then fail ~offset:name.offset "initial_count" name.text;
      let transitions = ref [] in
      while (peek ()).text = "step" do
        expect "step"; let src = ident () in expect "->"; let dst = ident () in expect ":";
        let a = take () in
        let action = match a.text with
          | "tau" -> Tau
          | "send" -> let c = ident () in let m = ident () in if not (List.exists (fun (ch:channel) -> ch.name = c.text) channels) then fail ~offset:c.offset "unknown_channel" c.text; Send (c.text,m.text)
          | "recv" -> let c = ident () in let m = ident () in if not (List.exists (fun (ch:channel) -> ch.name = c.text) channels) then fail ~offset:c.offset "unknown_channel" c.text; Recv (c.text,m.text)
          | _ -> fail ~offset:a.offset "syntax" "expected action"
        in
        expect ";";
        if not (List.exists (fun (s:local_state) -> s.name = src.text) states) then fail ~offset:src.offset "unknown_state" src.text;
        if not (List.exists (fun (s:local_state) -> s.name = dst.text) states) then fail ~offset:dst.offset "unknown_state" dst.text;
        transitions := {src=src.text; dst=dst.text; action; pos=src.offset} :: !transitions
      done;
      expect "}";
      processes := {name=name.text; states; transitions=List.rev !transitions; pos=name.offset} :: !processes
    done;
    let processes = List.rev !processes in
    if processes = [] then fail ~offset:(peek ()).offset "syntax" "expected process";
    expect "<eof>";
    unique "process" (List.map (fun (p:process_def) -> p.name,p.pos) processes);
    Ok {channels; processes}
  with Error e -> Result.Error e
let explore model ~goal ~max_configurations =
  try
    if max_configurations <= 0 then fail "limit" "max_configurations must be positive";
    let seen_goal = Hashtbl.create 16 in
    List.iter (fun (pn,sn) ->
      if Hashtbl.mem seen_goal pn then fail "duplicate_goal_process" pn;
      Hashtbl.add seen_goal pn ();
      let p = match List.find_opt (fun (p:process_def) -> p.name=pn) model.processes with Some p -> p | None -> fail "unknown_process" pn in
      if not (List.exists (fun (s:local_state) -> s.name=sn) p.states) then fail "unknown_state" (pn ^ "." ^ sn)
    ) goal.states;
    List.iter (fun cn -> if not (List.exists (fun (c:channel) -> c.name=cn) model.channels) then fail "unknown_channel" cn) goal.empty_channels;
    let replace key value pairs = List.map (fun (k,v) -> if k=key then (k,value) else (k,v)) pairs in
    let successors (states,queues) =
      List.concat_map (fun (p:process_def) ->
        List.filter_map (fun (index,(t:transition)) ->
          if List.assoc p.name states <> t.src then None else
          let next_queues = match t.action with
            | Tau -> Some queues
            | Send (c,m) -> let q = List.assoc c queues in let channel = List.find (fun (x:channel) -> x.name=c) model.channels in if List.length q < channel.capacity then Some (replace c (q @ [m]) queues) else None
            | Recv (c,m) -> (match List.assoc c queues with x::xs when x=m -> Some (replace c xs queues) | _ -> None)
          in Option.map (fun qs -> ({process=p.name; transition=index}, (replace p.name t.dst states,qs))) next_queues
        ) (List.mapi (fun i t -> i,t) p.transitions)
      ) model.processes
    in
    let initial_states = List.map (fun (p:process_def) -> p.name,(List.find (fun (s:local_state) -> s.initial) p.states).name) model.processes in
    let initial_queues = List.map (fun (c:channel) -> c.name,[]) model.channels in
    let ids = Hashtbl.create 32 and nodes = Hashtbl.create 32 and parents = Hashtbl.create 32 in
    let pending = Queue.create () in
    let count = ref 0 and edges = ref [] in
    let first_completion = ref None and first_deadlock = ref None and first_goal = ref None in
    let discover ((states,queues) as key) parent =
      let id = !count in incr count;
      Hashtbl.add ids key id;
      (match parent with None -> () | Some x -> Hashtbl.add parents id x);
      let completion = List.for_all (fun (p:process_def) -> let state = List.assoc p.name states in (List.find (fun (s:local_state) -> s.name=state) p.states).final) model.processes && List.for_all (fun (_,q) -> q=[]) queues in
      let deadlock = not completion && successors key = [] in
      let matches_goal = List.for_all (fun (p,s) -> List.assoc p states = s) goal.states && List.for_all (fun c -> List.assoc c queues = []) goal.empty_channels in
      let node = {id; states; queues; completion; deadlock; matches_goal} in
      Hashtbl.add nodes id node; Queue.add key pending;
      if completion && !first_completion=None then first_completion := Some id;
      if deadlock && !first_deadlock=None then first_deadlock := Some id;
      if matches_goal && !first_goal=None then first_goal := Some id;
      id
    in
    ignore (discover (initial_states,initial_queues) None);
    let interrupted = ref false in
    while not !interrupted && not (Queue.is_empty pending) do
      let key = Queue.take pending in
      let source = Hashtbl.find ids key in
      let rec visit = function
        | [] -> ()
        | (step,target_key)::rest ->
            (match Hashtbl.find_opt ids target_key with
             | Some target -> edges := {source; target; step} :: !edges; visit rest
             | None when !count >= max_configurations -> interrupted := true
             | None -> let target = discover target_key (Some (source,step)) in edges := {source; target; step} :: !edges; visit rest)
      in visit (successors key)
    done;
    let result = function
      | None -> if !interrupted then Unknown else Absent
      | Some id ->
          let rec build id configs steps = match Hashtbl.find_opt parents id with
            | None -> {configurations=id::configs; steps}
            | Some (prev,step) -> build prev (id::configs) (step::steps)
          in Found (build id [] [])
    in
    Ok { configurations=List.init !count (Hashtbl.find nodes); edges=List.rev !edges; status=(if !interrupted then Interrupted else Complete); completion=result !first_completion; deadlock=result !first_deadlock; goal=result !first_goal }
  with Error e -> Result.Error e
