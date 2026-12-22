type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind =
  | Sequential
  | Unconditional_jump
  | Conditional_taken
  | Conditional_fallthrough

type edge = {
  source : int;
  target : int;
  kind : edge_kind;
}

type origin = Entry | Incoming of edge

type contribution = {
  origin : origin;
  height : int;
}

type height_state = Unreached | Known of int | Conflict

type diagnostic =
  | Underflow of { index : int; required : int; available : int }
  | Inconsistent_height of { index : int; incoming : contribution list }
  | Fallthrough_past_end of { index : int }

type report = {
  successors : edge list array;
  states : height_state array;
  incoming : contribution list array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

let effect = function
  | Push _ -> (0, 1)
  | Pop -> (1, -1)
  | Dup -> (1, 1)
  | Add -> (2, -1)
  | Jump _ -> (0, 0)
  | Jump_if_zero _ -> (1, -1)
  | Return -> (1, -1)

let diagnostic_index = function
  | Underflow { index; _ }
  | Inconsistent_height { index; _ }
  | Fallthrough_past_end { index } -> index

let diagnostic_rank = function
  | Underflow _ -> 0
  | Inconsistent_height _ -> 1
  | Fallthrough_past_end _ -> 2

let compare_diagnostic a b =
  let c = Int.compare (diagnostic_index a) (diagnostic_index b) in
  if c <> 0 then c else Int.compare (diagnostic_rank a) (diagnostic_rank b)

let compare_contribution a b =
  let c = Stdlib.compare a.origin b.origin in
  if c <> 0 then c else Int.compare a.height b.height

let check code =
  let n = Array.length code in
  if n = 0 then invalid_arg "Stack_check.check: empty bytecode";
  Array.iteri
    (fun index -> function
      | Jump target | Jump_if_zero target ->
          if target < 0 || target >= n then
            invalid_arg
              (Printf.sprintf "Stack_check.check: invalid target %d at %d"
                 target index)
      | _ -> ())
    code;
  let falls_past_end = Array.make n false in
  let successors =
    Array.mapi
      (fun source instruction ->
        let edge kind target = { source; target; kind } in
        let next kind =
          if source + 1 < n then [edge kind (source + 1)]
          else (falls_past_end.(source) <- true; [])
        in
        match instruction with
        | Return -> []
        | Jump target -> [edge Unconditional_jump target]
        | Jump_if_zero target ->
            edge Conditional_taken target :: next Conditional_fallthrough
        | Push _ | Pop | Dup | Add -> next Sequential)
      code
  in
  (* This traversal deliberately ignores all stack effects. *)
  let reachable = Array.make n false in
  let structural_queue = Queue.create () in
  reachable.(0) <- true;
  Queue.add 0 structural_queue;
  while not (Queue.is_empty structural_queue) do
    let index = Queue.take structural_queue in
    List.iter
      (fun edge ->
        if not reachable.(edge.target) then begin
          reachable.(edge.target) <- true;
          Queue.add edge.target structural_queue
        end)
      successors.(index)
  done;
  let states = Array.make n Unreached in
  let incoming = Array.make n [] in
  let queue = Queue.create () in
  let receive target contribution =
    (* Each origin emits at most one numerical contribution. Keeping the
       check explicit also makes coincident conditional edges unambiguous. *)
    if not (List.exists (fun old -> old = contribution) incoming.(target)) then
      incoming.(target) <- contribution :: incoming.(target);
    match states.(target) with
    | Unreached ->
        states.(target) <- Known contribution.height;
        Queue.add target queue
    | Known height when height <> contribution.height ->
        states.(target) <- Conflict
    | Known _ | Conflict -> ()
  in
  receive 0 { origin = Entry; height = 0 };
  while not (Queue.is_empty queue) do
    let index = Queue.take queue in
    match states.(index) with
    | Unreached | Conflict -> ()
    | Known height ->
        let required, delta = effect code.(index) in
        if height >= required then begin
          let outgoing_height = height + delta in
          (* A self edge can change the source to Conflict during this loop.
             Recheck before emitting each subsequent edge. *)
          List.iter
            (fun edge ->
              match states.(index) with
              | Known _ ->
                  receive edge.target
                    { origin = Incoming edge; height = outgoing_height }
              | Unreached | Conflict -> ())
            successors.(index)
        end
  done;
  Array.iteri
    (fun index xs -> incoming.(index) <- List.sort compare_contribution xs)
    incoming;
  let diagnostics = ref [] in
  let unreachable = ref [] in
  let maximum = ref 0 in
  for index = 0 to n - 1 do
    if not reachable.(index) then unreachable := index :: !unreachable;
    if reachable.(index) && falls_past_end.(index) then
      diagnostics := Fallthrough_past_end { index } :: !diagnostics;
    match states.(index) with
    | Unreached -> ()
    | Conflict ->
        diagnostics :=
          Inconsistent_height { index; incoming = incoming.(index) }
          :: !diagnostics
    | Known available ->
        let required, delta = effect code.(index) in
        if available < required then
          diagnostics := Underflow { index; required; available } :: !diagnostics
        else
          maximum := max !maximum (max available (available + delta))
  done;
  let diagnostics = List.sort compare_diagnostic !diagnostics in
  {
    successors;
    states;
    incoming;
    diagnostics;
    unreachable = List.rev !unreachable;
    max_height = (if diagnostics = [] then Some !maximum else None);
  }
