type error = { offset : int option; message : string }
type action = Tau | Send of string * string | Recv of string * string
type transition = { src : string; dst : string; action : action }
type process = { name : string; states : (string * bool * bool) list; transitions : transition list }
type model = { channels : (string * int) list; processes : process list }
type goal = { states : (string * string) list; empty_channels : string list }
type configuration = { id : int; states : (string * string) list; queues : (string * string list) list; completion : bool; deadlock : bool; matches_goal : bool }
type step = { process : string; transition : int }
type edge = { source : int; target : int; step : step }
type path = { configurations : int list; steps : step list }
type search_result = Found of path | Absent | Unknown
type status = Complete | Interrupted
type report = { configurations : configuration list; edges : edge list; status : status; completion : search_result; deadlock : search_result; goal : search_result }
exception Error of error
let fail ?offset message = raise (Error { offset; message })
let reserved = ["channel"; "capacity"; "process"; "state"; "initial"; "final"; "step"; "tau"; "send"; "recv"]
let parse source =
  try
    let n = String.length source in
    let tokens = ref [] in
    let rec lex i =
      if i < n then match source.[i] with
      | ' ' | '\t' | '\r' | '\n' -> lex (i+1)
      | '{' | '}' | ';' | ':' as c -> tokens := (String.make 1 c, i) :: !tokens; lex (i+1)
      | '-' when i+1 < n && source.[i+1] = '>' -> tokens := ("->",i) :: !tokens; lex (i+2)
      | 'a'..'z' ->
          let j = ref (i+1) in
          while !j < n && (match source.[!j] with 'a'..'z' | '0'..'9' | '_' -> true | _ -> false) do incr j done;
          tokens := (String.sub source i (!j-i),i) :: !tokens; lex !j
      | '0'..'9' | '-' ->
          let j = ref (i+1) in
          while !j < n && (match source.[!j] with '0'..'9' -> true | _ -> false) do incr j done;
          tokens := (String.sub source i (!j-i),i) :: !tokens; lex !j
      | _ -> fail ~offset:i "Carattere non valido"
    in
    lex 0;
    let ts = Array.of_list (List.rev !tokens) in
    let pos = ref 0 in
    let peek () = if !pos < Array.length ts then fst ts.(!pos) else "<eof>" in
    let off () = if !pos < Array.length ts then snd ts.(!pos) else n in
    let take () = let x = peek () in if x = "<eof>" then fail ~offset:(off ()) "Fine sorgente inattesa"; incr pos; x in
    let expect x = if peek () <> x then fail ~offset:(off ()) ("Atteso " ^ x) else ignore (take ()) in
    let name () = let o = off () in let x = take () in if String.length x = 0 || not (x.[0] >= 'a' && x.[0] <= 'z') || List.mem x reserved then fail ~offset:o "Identificatore non valido"; (x,o) in
    let channels = ref [] and processes = ref [] in
    while peek () = "channel" do
      expect "channel"; let c,co = name () in
      if List.exists (fun (x,_) -> x=c) !channels then fail ~offset:co ("Canale duplicato: " ^ c);
      expect "capacity"; let o = off () in let s = take () in
      let cap = match int_of_string_opt s with Some x -> x | None -> fail ~offset:o "Capacità non valida" in
      if cap <= 0 then fail ~offset:o "Capacità non positiva";
      expect ";"; channels := !channels @ [c,cap]
    done;
    while peek () = "process" do
      expect "process"; let p,po = name () in
      if List.exists (fun q -> q.name=p) !processes then fail ~offset:po ("Processo duplicato: " ^ p);
      expect "{"; let states = ref [] in
      while peek () = "state" do
        expect "state"; let s,so = name () in
        if List.exists (fun (x,_,_) -> x=s) !states then fail ~offset:so ("Stato duplicato: " ^ s);
        let initial = peek () = "initial" in if initial then expect "initial";
        let final = peek () = "final" in if final then expect "final";
        expect ";"; states := !states @ [s,initial,final]
      done;
      if !states = [] then fail ~offset:(off ()) "Il processo deve avere almeno uno stato";
      if List.length (List.filter (fun (_,i,_) -> i) !states) <> 1 then fail ~offset:po "Il processo deve avere esattamente uno stato iniziale";
      let transitions = ref [] in
      while peek () = "step" do
        expect "step"; let src,src_o = name () in expect "->"; let dst,dst_o = name () in expect ":";
        if not (List.exists (fun (s,_,_) -> s=src) !states) then fail ~offset:src_o ("Stato inesistente: " ^ src);
        if not (List.exists (fun (s,_,_) -> s=dst) !states) then fail ~offset:dst_o ("Stato inesistente: " ^ dst);
        let action = match peek () with
          | "tau" -> expect "tau"; Tau
          | "send" | "recv" as kind -> ignore (take ()); let c,co = name () in let m,_ = name () in
              if not (List.mem_assoc c !channels) then fail ~offset:co ("Canale inesistente: " ^ c);
              if kind = "send" then Send (c,m) else Recv (c,m)
          | _ -> fail ~offset:(off ()) "Azione non valida"
        in expect ";"; transitions := !transitions @ [{src;dst;action}]
      done;
      expect "}"; processes := !processes @ [{name=p;states= !states;transitions= !transitions}]
    done;
    if !processes = [] then fail ~offset:(off ()) "È richiesto almeno un processo";
    if peek () <> "<eof>" then fail ~offset:(off ()) "Testo inatteso";
    Ok {channels= !channels; processes= !processes}
  with Error e -> Result.Error e
let explore model ~goal ~max_configurations =
  try
    if max_configurations <= 0 then fail "Limite non positivo";
    let seen_goal = Hashtbl.create 8 in
    List.iter (fun (p,s) ->
      if Hashtbl.mem seen_goal p then fail ("Processo ripetuto nell'obiettivo: " ^ p);
      Hashtbl.add seen_goal p ();
      match List.find_opt (fun q -> q.name=p) model.processes with
      | None -> fail ("Processo inesistente: " ^ p)
      | Some q -> if not (List.exists (fun (x,_,_) -> x=s) q.states) then fail ("Stato inesistente: " ^ s)) goal.states;
    List.iter (fun c -> if not (List.mem_assoc c model.channels) then fail ("Canale inesistente: " ^ c)) goal.empty_channels;
    let replace key value xs = List.map (fun (k,v) -> if k=key then (k,value) else (k,v)) xs in
    let enabled (states,queues) =
      List.concat_map (fun p ->
        let current = List.assoc p.name states in
        List.filter_map (fun (i,t) ->
          if t.src <> current then None else
          let updated = match t.action with
            | Tau -> Some queues
            | Send (c,m) -> let q = List.assoc c queues in if List.length q < List.assoc c model.channels then Some (replace c (q @ [m]) queues) else None
            | Recv (c,m) -> (match List.assoc c queues with x::xs when x=m -> Some (replace c xs queues) | _ -> None)
          in Option.map (fun qs -> ({process=p.name;transition=i}, (replace p.name t.dst states,qs))) updated
        ) (List.mapi (fun i t -> i,t) p.transitions)
      ) model.processes
    in
    let initial = (List.map (fun p -> let s,_,_ = List.find (fun (_,i,_) -> i) p.states in p.name,s) model.processes, List.map (fun (c,_) -> c,[]) model.channels) in
    let ids = Hashtbl.create 128 and configs = Hashtbl.create 128 and parents = Hashtbl.create 128 in
    let pending = Queue.create () and edges = ref [] and count = ref 0 in
    let first_completion = ref None and first_deadlock = ref None and first_goal = ref None in
    let add key parent =
      let id = !count in incr count; Hashtbl.add ids key id;
      Option.iter (fun p -> Hashtbl.add parents id p) parent;
      let states,queues = key in
      let completion = List.for_all (fun p -> let s = List.assoc p.name states in List.exists (fun (x,_,f) -> x=s && f) p.states) model.processes && List.for_all (fun (_,q) -> q=[]) queues in
      let deadlock = not completion && enabled key = [] in
      let matches_goal = List.for_all (fun (p,s) -> List.assoc p states=s) goal.states && List.for_all (fun c -> List.assoc c queues=[]) goal.empty_channels in
      let cfg = {id;states;queues;completion;deadlock;matches_goal} in
      Hashtbl.add configs id cfg; Queue.add (id,key) pending;
      if completion && !first_completion=None then first_completion := Some id;
      if deadlock && !first_deadlock=None then first_deadlock := Some id;
      if matches_goal && !first_goal=None then first_goal := Some id;
      id
    in
    ignore (add initial None);
    let interrupted = ref false in
    while not !interrupted && not (Queue.is_empty pending) do
      let source,key = Queue.take pending in
      let rec visit = function
        | [] -> ()
        | (step,next)::rest ->
            (match Hashtbl.find_opt ids next with
             | Some target -> edges := {source;target;step} :: !edges; visit rest
             | None when !count = max_configurations -> interrupted := true
             | None -> let target = add next (Some (source,step)) in edges := {source;target;step} :: !edges; visit rest)
      in visit (enabled key)
    done;
    let path id =
      let rec loop id cs ss = match Hashtbl.find_opt parents id with
        | None -> {configurations=id::cs;steps=ss}
        | Some (prev,step) -> loop prev (id::cs) (step::ss)
      in loop id [] []
    in
    let result = function Some id -> Found (path id) | None -> if !interrupted then Unknown else Absent in
    Ok {configurations=List.init !count (Hashtbl.find configs);edges=List.rev !edges;status=(if !interrupted then Interrupted else Complete);completion=result !first_completion;deadlock=result !first_deadlock;goal=result !first_goal}
  with Error e -> Result.Error e
