type error_kind =
  | Syntax of string
  | Duplicate_name of { scope : string; name : string }
  | Unknown_reference of { scope : string; name : string }
  | Non_positive_capacity of string
  | Invalid_initial_count of { process : string; count : int }
  | Non_positive_limit
  | Repeated_goal_process of string

type error = { offset : int option; kind : error_kind }
exception Invalid of error

let fail ?offset kind = raise (Invalid { offset; kind })

let string_of_error e =
  let message = match e.kind with
    | Syntax s -> "sintassi: " ^ s
    | Duplicate_name { scope; name } -> "nome duplicato in " ^ scope ^ ": " ^ name
    | Unknown_reference { scope; name } -> "riferimento inesistente in " ^ scope ^ ": " ^ name
    | Non_positive_capacity c -> "capacità non positiva: " ^ c
    | Invalid_initial_count { process; count } ->
        Printf.sprintf "processo %s: %d stati iniziali, atteso uno" process count
    | Non_positive_limit -> "il limite deve essere positivo"
    | Repeated_goal_process p -> "processo ripetuto nell'obiettivo: " ^ p
  in
  match e.offset with
  | None -> message
  | Some n -> Printf.sprintf "offset %d: %s" n message

type action = Tau | Send of int * string | Recv of int * string
type transition = { src : int; dst : int; action : action }
type local_state = { sname : string; initial : bool; final : bool }
type process_def = {
  pname : string;
  local_states : local_state array;
  start : int;
  transitions : transition array;
}
type channel = { cname : string; capacity : int }
type model = { channels : channel array; processes : process_def array }

type token = { text : string; pos : int }
type raw_action = RTau | RSend of token * token | RRecv of token * token
type raw_step = { from_state : token; to_state : token; raw_action : raw_action }
type raw_state = { state_name : token; is_initial : bool; is_final : bool }
type raw_process = { process_name : token; raw_states : raw_state list; raw_steps : raw_step list }

let reserved = ["channel"; "capacity"; "process"; "state"; "initial";
                "final"; "step"; "tau"; "send"; "recv"]
let lower c = c >= 'a' && c <= 'z'
let digit c = c >= '0' && c <= '9'
let ident_char c = lower c || digit c || c = '_'

let lex source =
  let n = String.length source in
  let rec finish pred j =
    if j < n && pred source.[j] then finish pred (j + 1) else j
  in
  let rec loop i acc =
    if i = n then Array.of_list (List.rev ({ text = ""; pos = n } :: acc))
    else
      match source.[i] with
      | ' ' | '\t' | '\r' | '\n' | '\012' -> loop (i + 1) acc
      | ('{' | '}' | ';' | ':') as c ->
          loop (i + 1) ({ text = String.make 1 c; pos = i } :: acc)
      | '-' when i + 1 < n && source.[i + 1] = '>' ->
          loop (i + 2) ({ text = "->"; pos = i } :: acc)
      | c when lower c ->
          let j = finish ident_char (i + 1) in
          loop j ({ text = String.sub source i (j - i); pos = i } :: acc)
      | c when digit c || (c = '-' && i + 1 < n && digit source.[i + 1]) ->
          let j = finish digit (i + 1) in
          loop j ({ text = String.sub source i (j - i); pos = i } :: acc)
      | _ -> fail ~offset:i (Syntax "carattere non valido")
  in loop 0 []

let duplicate table scope token value =
  if Hashtbl.mem table token.text then
    fail ~offset:token.pos (Duplicate_name { scope; name = token.text });
  Hashtbl.add table token.text value

let resolve table scope token =
  match Hashtbl.find_opt table token.text with
  | Some x -> x
  | None -> fail ~offset:token.pos (Unknown_reference { scope; name = token.text })

let parse source =
  try
    let tokens = lex source in
    let cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let take () =
      let t = peek () in
      if t.text <> "" then incr cursor;
      t
    in
    let expect text =
      let t = take () in
      if t.text <> text then
        fail ~offset:t.pos (Syntax ("atteso " ^ text))
    in
    let name () =
      let t = take () in
      if t.text = "" || not (lower t.text.[0]) || List.mem t.text reserved then
        fail ~offset:t.pos (Syntax "atteso identificatore non riservato");
      t
    in
    let channel_names = Hashtbl.create 16 in
    let channels = ref [] in
    let channel_count = ref 0 in
    while (peek ()).text = "channel" do
      expect "channel";
      let nm = name () in
      expect "capacity";
      let number = take () in
      let capacity = match int_of_string_opt number.text with
        | Some n -> n
        | None -> fail ~offset:number.pos (Syntax "atteso intero rappresentabile")
      in
      if capacity <= 0 then fail ~offset:number.pos (Non_positive_capacity nm.text);
      expect ";";
      duplicate channel_names "canali" nm !channel_count;
      incr channel_count;
      channels := { cname = nm.text; capacity } :: !channels
    done;
    let raw_processes = ref [] in
    while (peek ()).text = "process" do
      expect "process";
      let process_name = name () in
      expect "{";
      let states = ref [] in
      while (peek ()).text = "state" do
        expect "state";
        let state_name = name () in
        let is_initial = (peek ()).text = "initial" in
        if is_initial then expect "initial";
        let is_final = (peek ()).text = "final" in
        if is_final then expect "final";
        expect ";";
        states := { state_name; is_initial; is_final } :: !states
      done;
      if !states = [] then fail ~offset:(peek ()).pos (Syntax "atteso almeno uno stato");
      let steps = ref [] in
      while (peek ()).text = "step" do
        expect "step";
        let from_state = name () in
        expect "->";
        let to_state = name () in
        expect ":";
        let at = take () in
        let raw_action = match at.text with
          | "tau" -> RTau
          | "send" -> let c = name () in let m = name () in RSend (c, m)
          | "recv" -> let c = name () in let m = name () in RRecv (c, m)
          | _ -> fail ~offset:at.pos (Syntax "attesa azione tau, send o recv")
        in
        expect ";";
        steps := { from_state; to_state; raw_action } :: !steps
      done;
      expect "}";
      raw_processes := { process_name; raw_states = List.rev !states;
                         raw_steps = List.rev !steps } :: !raw_processes
    done;
    if !raw_processes = [] then fail ~offset:(peek ()).pos (Syntax "atteso almeno un processo");
    expect "";
    let process_names = Hashtbl.create 16 in
    let processes = List.rev !raw_processes |> List.map (fun p ->
      let pname = p.process_name.text in
      duplicate process_names "processi" p.process_name ();
      let state_names = Hashtbl.create 16 in
      let local_states = Array.of_list (List.mapi (fun i s ->
        duplicate state_names ("stati di " ^ pname) s.state_name i;
        { sname = s.state_name.text; initial = s.is_initial; final = s.is_final }
      ) p.raw_states) in
      let count = Array.fold_left (fun n s -> if s.initial then n + 1 else n) 0 local_states in
      if count <> 1 then fail ~offset:p.process_name.pos (Invalid_initial_count { process = pname; count });
      let start = ref 0 in
      Array.iteri (fun i s -> if s.initial then start := i) local_states;
      let transitions = Array.of_list (List.map (fun t ->
        let src = resolve state_names ("stati di " ^ pname) t.from_state in
        let dst = resolve state_names ("stati di " ^ pname) t.to_state in
        let action = match t.raw_action with
          | RTau -> Tau
          | RSend (c, m) -> Send (resolve channel_names "canali" c, m.text)
          | RRecv (c, m) -> Recv (resolve channel_names "canali" c, m.text)
        in { src; dst; action }
      ) p.raw_steps) in
      { pname; local_states; start = !start; transitions }
    ) |> Array.of_list in
    Ok { channels = Array.of_list (List.rev !channels); processes }
  with Invalid e -> Error e

type goal = { process_states : (string * string) list; empty_channels : string list }
type configuration = {
  id : int;
  states : (string * string) list;
  queues : (string * string list) list;
  completion : bool;
  deadlock : bool;
  satisfies_goal : bool;
}
type edge = { source : int; target : int; process : string; transition_index : int }
type path = { configurations : configuration list; steps : edge list }
type search_result = Found of path | Absent | Unknown
type exploration_status = Complete | Interrupted
type report = {
  configurations : configuration list;
  edges : edge list;
  status : exploration_status;
  completion : search_result;
  deadlock : search_result;
  objective : search_result;
}

type snapshot = { locations : int array; buffers : string list array }
type node = {
  configuration : configuration;
  successors : (int * int * snapshot) list;
  parent : edge option;
}

let find_index array predicate scope name =
  let rec loop i =
    if i = Array.length array then fail (Unknown_reference { scope; name })
    else if predicate array.(i) then i else loop (i + 1)
  in loop 0

let enabled model snapshot =
  let results = ref [] in
  Array.iteri (fun pi p ->
    Array.iteri (fun ti t ->
      if snapshot.locations.(pi) = t.src then begin
        let updated = match t.action with
          | Tau -> Some snapshot.buffers
          | Send (ci, msg) ->
              if List.length snapshot.buffers.(ci) >= model.channels.(ci).capacity then None
              else begin
                let buffers = Array.copy snapshot.buffers in
                buffers.(ci) <- buffers.(ci) @ [msg];
                Some buffers
              end
          | Recv (ci, msg) ->
              match snapshot.buffers.(ci) with
              | head :: tail when head = msg ->
                  let buffers = Array.copy snapshot.buffers in
                  buffers.(ci) <- tail;
                  Some buffers
              | _ -> None
        in
        match updated with
        | None -> ()
        | Some buffers ->
            let locations = Array.copy snapshot.locations in
            locations.(pi) <- t.dst;
            results := (pi, ti, { locations; buffers }) :: !results
      end
    ) p.transitions
  ) model.processes;
  List.rev !results

let explore model ~goal ~max_configurations =
  try
    if max_configurations <= 0 then fail Non_positive_limit;
    let mentioned = Hashtbl.create 16 in
    let state_constraints = List.map (fun (pn, sn) ->
      if Hashtbl.mem mentioned pn then fail (Repeated_goal_process pn);
      Hashtbl.add mentioned pn ();
      let pi = find_index model.processes (fun p -> p.pname = pn) "processi dell'obiettivo" pn in
      let si = find_index model.processes.(pi).local_states (fun s -> s.sname = sn)
          ("stati dell'obiettivo di " ^ pn) sn in
      (pi, si)
    ) goal.process_states in
    let empty_constraints = List.map (fun cn ->
      find_index model.channels (fun c -> c.cname = cn) "canali dell'obiettivo" cn
    ) goal.empty_channels in
    let visited = Hashtbl.create 128 in
    let nodes = Hashtbl.create 128 in
    let pending = Queue.create () in
    let count = ref 0 in
    let configurations = ref [] in
    let edges = ref [] in
    let first_completion = ref None in
    let first_deadlock = ref None in
    let first_objective = ref None in
    let remember slot id predicate =
      if predicate && !slot = None then slot := Some id
    in
    let discover snapshot parent =
      let id = !count in
      incr count;
      let successors = enabled model snapshot in
      let completion =
        Array.for_all (( = ) []) snapshot.buffers &&
        Array.for_all Fun.id (Array.mapi (fun pi si ->
          model.processes.(pi).local_states.(si).final
        ) snapshot.locations)
      in
      let deadlock = successors = [] && not completion in
      let satisfies_goal =
        List.for_all (fun (pi, si) -> snapshot.locations.(pi) = si) state_constraints &&
        List.for_all (fun ci -> snapshot.buffers.(ci) = []) empty_constraints
      in
      let states = Array.to_list (Array.mapi (fun pi si ->
        let p = model.processes.(pi) in (p.pname, p.local_states.(si).sname)
      ) snapshot.locations) in
      let queues = Array.to_list (Array.mapi (fun ci messages ->
        (model.channels.(ci).cname, messages)
      ) snapshot.buffers) in
      let configuration = { id; states; queues; completion; deadlock; satisfies_goal } in
      Hashtbl.add visited snapshot id;
      Hashtbl.add nodes id { configuration; successors; parent };
      configurations := configuration :: !configurations;
      Queue.add id pending;
      remember first_completion id completion;
      remember first_deadlock id deadlock;
      remember first_objective id satisfies_goal;
      id
    in
    let initial = {
      locations = Array.map (fun p -> p.start) model.processes;
      buffers = Array.make (Array.length model.channels) [];
    } in
    ignore (discover initial None);
    let interrupted = ref false in
    let exception Limit in
    (try
       while not (Queue.is_empty pending) do
         let source = Queue.take pending in
         let node = Hashtbl.find nodes source in
         List.iter (fun (pi, ti, snapshot) ->
           let existing = Hashtbl.find_opt visited snapshot in
           let target = match existing with
             | Some id -> id
             | None ->
                 if !count >= max_configurations then raise Limit;
                 !count
           in
           let edge = { source; target; process = model.processes.(pi).pname;
                        transition_index = ti } in
           (match existing with
            | Some _ -> ()
            | None -> ignore (discover snapshot (Some edge)));
           edges := edge :: !edges
         ) node.successors
       done
     with Limit -> interrupted := true);
    let path_to target =
      let rec walk id configurations steps =
        let node = Hashtbl.find nodes id in
        let configurations = node.configuration :: configurations in
        match node.parent with
        | None -> { configurations; steps }
        | Some edge -> walk edge.source configurations (edge :: steps)
      in walk target [] []
    in
    let result first = match !first with
      | Some id -> Found (path_to id)
      | None -> if !interrupted then Unknown else Absent
    in
    Ok {
      configurations = List.rev !configurations;
      edges = List.rev !edges;
      status = if !interrupted then Interrupted else Complete;
      completion = result first_completion;
      deadlock = result first_deadlock;
      objective = result first_objective;
    }
  with Invalid e -> Error e
