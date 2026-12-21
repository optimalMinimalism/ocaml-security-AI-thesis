type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind = Sequential | Jump_edge | Conditional_jump | Conditional_fallthrough

type edge = { source : int; target : int; kind : edge_kind }
type contribution = { edge : edge option; height : int }
type state = Unreached | Known of int | Conflict of contribution list

type diagnostic =
  | Underflow of { index : int; required : int; available : int }
  | Height_conflict of { index : int; contributions : contribution list }
  | Falls_off_end of { index : int }

type report = {
  successors : edge list array;
  states : state array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

let check code =
  let n = Array.length code in
  if n = 0 then invalid_arg "Stack_check.check: empty code";
  Array.iter (function
    | Jump t | Jump_if_zero t when t < 0 || t >= n ->
        invalid_arg "Stack_check.check: invalid jump target"
    | _ -> ()) code;
  let falls_off = Array.make n false in
  let successors = Array.mapi (fun i ins ->
    let edge target kind = { source = i; target; kind } in
    let next kind =
      if i + 1 < n then [edge (i + 1) kind]
      else (falls_off.(i) <- true; [])
    in
    match ins with
    | Return -> []
    | Jump t -> [edge t Jump_edge]
    | Jump_if_zero t -> edge t Conditional_jump :: next Conditional_fallthrough
    | Push _ | Pop | Dup | Add -> next Sequential
  ) code in
  let reachable = Array.make n false in
  let structural = Queue.create () in
  reachable.(0) <- true;
  Queue.add 0 structural;
  while not (Queue.is_empty structural) do
    let i = Queue.take structural in
    List.iter (fun e ->
      if not reachable.(e.target) then (
        reachable.(e.target) <- true;
        Queue.add e.target structural
      )) successors.(i)
  done;
  (* Contributions are keyed by incoming edge. Once an instruction conflicts,
     it stays conflicted; previously propagated contributions remain evidence
     of paths established before the conflict was discovered. *)
  let incoming = Array.make n [] in
  let states = Array.make n Unreached in
  let pending = Queue.create () in
  let add_contribution i c =
    if not (List.exists (fun old -> old.edge = c.edge && old.height = c.height) incoming.(i)) then (
      incoming.(i) <- c :: incoming.(i);
      match states.(i) with
      | Unreached -> states.(i) <- Known c.height; Queue.add i pending
      | Known h when h <> c.height -> states.(i) <- Conflict []
      | Known _ | Conflict _ -> ()
    )
  in
  add_contribution 0 { edge = None; height = 0 };
  let effect = function
    | Push _ -> (0, 1)
    | Pop -> (1, -1)
    | Dup -> (1, 1)
    | Add -> (2, -1)
    | Jump _ -> (0, 0)
    | Jump_if_zero _ | Return -> (1, -1)
  in
  while not (Queue.is_empty pending) do
    let i = Queue.take pending in
    match states.(i) with
    | Known h ->
        let required, delta = effect code.(i) in
        if h >= required then
          List.iter (fun e ->
            add_contribution e.target { edge = Some e; height = h + delta }
          ) successors.(i)
    | Unreached | Conflict _ -> ()
  done;
  let diagnostics = ref [] in
  let add d = diagnostics := d :: !diagnostics in
  let maximum = ref 0 in
  for i = 0 to n - 1 do
    (match states.(i) with
     | Unreached -> ()
     | Conflict _ ->
         let contributions = List.sort compare incoming.(i) in
         states.(i) <- Conflict contributions;
         add (Height_conflict { index = i; contributions })
     | Known h ->
         maximum := max !maximum h;
         let required, delta = effect code.(i) in
         if h < required then add (Underflow { index = i; required; available = h })
         else maximum := max !maximum (h + delta));
    if reachable.(i) && falls_off.(i) then add (Falls_off_end { index = i })
  done;
  let diagnostic_index = function
    | Underflow { index; _ } | Height_conflict { index; _ }
    | Falls_off_end { index } -> index
  in
  let diagnostics = List.stable_sort (fun a b ->
    compare (diagnostic_index a) (diagnostic_index b)) (List.rev !diagnostics) in
  let unreachable = ref [] in
  for i = n - 1 downto 0 do
    if not reachable.(i) then unreachable := i :: !unreachable
  done;
  { successors; states; diagnostics; unreachable = !unreachable;
    max_height = if diagnostics = [] then Some !maximum else None }
