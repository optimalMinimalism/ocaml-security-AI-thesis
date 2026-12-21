type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind = Sequential | Unconditional_jump | Conditional_jump | Conditional_fallthrough

type edge = { source : int; target : int; kind : edge_kind }

type origin = Entry | Incoming of edge

type contribution = { origin : origin; height : int }

type state = Unreached | Known of int | Conflict of contribution list

type diagnostic =
  | Stack_underflow of { index : int; required : int; available : int }
  | Inconsistent_heights of { index : int; contributions : contribution list }
  | Fallthrough_out_of_bounds of { index : int }

type report = {
  successors : edge list array;
  states : state array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

let requirements = function
  | Push _ -> (0, 1)
  | Pop -> (1, -1)
  | Dup -> (1, 1)
  | Add -> (2, -1)
  | Jump _ -> (0, 0)
  | Jump_if_zero _ -> (1, -1)
  | Return -> (1, -1)

let check code =
  let n = Array.length code in
  if n = 0 then invalid_arg "Stack_check.check: empty code";
  Array.iter (function
    | Jump target | Jump_if_zero target when target < 0 || target >= n ->
        invalid_arg "Stack_check.check: invalid jump target"
    | _ -> ()) code;
  let falls_off = Array.make n false in
  let successors = Array.mapi (fun source instruction ->
    let edge target kind = { source; target; kind } in
    let sequential kind =
      if source + 1 < n then [edge (source + 1) kind]
      else (falls_off.(source) <- true; [])
    in
    match instruction with
    | Return -> []
    | Jump target -> [edge target Unconditional_jump]
    | Jump_if_zero target ->
        edge target Conditional_jump :: sequential Conditional_fallthrough
    | Push _ | Pop | Dup | Add -> sequential Sequential
  ) code in
  let reachable = Array.make n false in
  let structural = Queue.create () in
  reachable.(0) <- true;
  Queue.add 0 structural;
  while not (Queue.is_empty structural) do
    let i = Queue.take structural in
    List.iter (fun edge ->
      if not reachable.(edge.target) then begin
        reachable.(edge.target) <- true;
        Queue.add edge.target structural
      end
    ) successors.(i)
  done;
  let states = Array.make n Unreached in
  let contributions = Array.make n [] in
  let pending = Queue.create () in
  let add index contribution =
    if not (List.mem contribution contributions.(index)) then begin
      contributions.(index) <- contribution :: contributions.(index);
      match states.(index) with
      | Unreached ->
          states.(index) <- Known contribution.height;
          Queue.add index pending
      | Known height when height <> contribution.height ->
          states.(index) <- Conflict []
      | Known _ | Conflict _ -> ()
    end
  in
  add 0 { origin = Entry; height = 0 };
  while not (Queue.is_empty pending) do
    let i = Queue.take pending in
    match states.(i) with
    | Unreached | Conflict _ -> ()
    | Known height ->
        let required, delta = requirements code.(i) in
        if height >= required then begin
          let output = height + delta in
          List.iter (fun edge ->
            add edge.target { origin = Incoming edge; height = output }
          ) successors.(i)
        end
  done;
  let diagnostics = ref [] in
  let unreachable = ref [] in
  let maximum = ref 0 in
  for i = 0 to n - 1 do
    if not reachable.(i) then unreachable := i :: !unreachable;
    begin match states.(i) with
    | Unreached -> ()
    | Conflict _ ->
        let incoming = List.sort compare contributions.(i) in
        states.(i) <- Conflict incoming;
        diagnostics := Inconsistent_heights { index = i; contributions = incoming } :: !diagnostics
    | Known height ->
        maximum := max !maximum height;
        let required, delta = requirements code.(i) in
        if height < required then
          diagnostics := Stack_underflow { index = i; required; available = height } :: !diagnostics
        else maximum := max !maximum (height + delta)
    end;
    if reachable.(i) && falls_off.(i) then
      diagnostics := Fallthrough_out_of_bounds { index = i } :: !diagnostics
  done;
  let diagnostics = List.rev !diagnostics in
  { successors; states; diagnostics; unreachable = List.rev !unreachable;
    max_height = (if diagnostics = [] then Some !maximum else None) }
