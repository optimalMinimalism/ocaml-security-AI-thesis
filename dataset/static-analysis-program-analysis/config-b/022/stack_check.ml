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

type incoming = Entry | Via of edge

type contribution = {
  incoming : incoming;
  height : int;
}

type height_state = Unreached | Known of int | Conflict

type diagnostic =
  | Underflow of { index : int; required : int; available : int }
  | Height_conflict of { index : int; contributions : contribution list }
  | Fallthrough_out_of_bounds of { index : int }

type report = {
  successors : edge list array;
  heights : height_state array;
  incoming_heights : contribution list array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

(* Numero minimo di elementi e variazione netta dell'altezza. *)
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
  | Height_conflict { index; _ }
  | Fallthrough_out_of_bounds { index } -> index

let compare_diagnostic a b =
  let c = Int.compare (diagnostic_index a) (diagnostic_index b) in
  if c <> 0 then c else Stdlib.compare a b

let check program =
  let n = Array.length program in
  if n = 0 then invalid_arg "Stack_check.check: programma vuoto";
  Array.iteri
    (fun index instruction ->
      match instruction with
      | Jump target | Jump_if_zero target ->
          if target < 0 || target >= n then
            invalid_arg
              (Printf.sprintf
                 "Stack_check.check: salto fuori intervallo a %d: %d"
                 index target)
      | _ -> ())
    program;

  let missing_fallthrough = Array.make n false in
  let successors =
    Array.mapi
      (fun source instruction ->
        let edge kind target = { source; target; kind } in
        let next kind =
          if source + 1 < n then [edge kind (source + 1)]
          else begin
            missing_fallthrough.(source) <- true;
            []
          end
        in
        match instruction with
        | Return -> []
        | Jump target -> [edge Unconditional_jump target]
        | Jump_if_zero target ->
            edge Conditional_taken target :: next Conditional_fallthrough
        | Push _ | Pop | Dup | Add -> next Sequential)
      program
  in

  (* Raggiungibilita indipendente dalla disponibilita di elementi. *)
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

  let heights = Array.make n Unreached in
  let incoming_heights = Array.make n [] in
  let processed = Array.make n false in
  let work = Queue.create () in
  let receive index contribution =
    if not (List.mem contribution incoming_heights.(index)) then begin
      incoming_heights.(index) <- contribution :: incoming_heights.(index);
      match heights.(index) with
      | Unreached ->
          heights.(index) <- Known contribution.height;
          Queue.add index work
      | Known height when height <> contribution.height ->
          heights.(index) <- Conflict
      | Known _ | Conflict -> ()
    end
  in
  receive 0 { incoming = Entry; height = 0 };
  (* FIFO deterministica; per i condizionali viene prima l'arco preso.
     Ogni nodo emette al massimo una volta. Eventuali contributi emessi
     prima della scoperta di un conflitto rimangono nel risultato. *)
  while not (Queue.is_empty work) do
    let index = Queue.take work in
    match heights.(index) with
    | Known height when not processed.(index) ->
        processed.(index) <- true;
        let required, delta = effect program.(index) in
        if height >= required then
          List.iter
            (fun edge ->
              receive edge.target
                { incoming = Via edge; height = height + delta })
            successors.(index)
    | Unreached | Known _ | Conflict -> ()
  done;

  let diagnostics = ref [] in
  let unreachable = ref [] in
  for index = 0 to n - 1 do
    incoming_heights.(index) <-
      List.sort Stdlib.compare incoming_heights.(index);
    if not reachable.(index) then unreachable := index :: !unreachable;
    if reachable.(index) && missing_fallthrough.(index) then
      diagnostics := Fallthrough_out_of_bounds { index } :: !diagnostics;
    (match heights.(index) with
     | Conflict ->
         diagnostics :=
           Height_conflict
             { index; contributions = incoming_heights.(index) }
           :: !diagnostics
     | Unreached | Known _ -> ());
    let required, _ = effect program.(index) in
    let received_heights =
      List.map (fun contribution -> contribution.height)
        incoming_heights.(index)
      |> List.sort_uniq Int.compare
    in
    List.iter
      (fun available ->
        if available < required then
          diagnostics :=
            Underflow { index; required; available } :: !diagnostics)
      received_heights
  done;
  let diagnostics = List.sort compare_diagnostic !diagnostics in
  let max_height =
    if diagnostics <> [] then None
    else begin
      let maximum = ref 0 in
      Array.iteri
        (fun index state ->
          match state with
          | Known height ->
              let _, delta = effect program.(index) in
              maximum := max !maximum (max height (height + delta))
          | Unreached | Conflict -> ())
        heights;
      Some !maximum
    end
  in
  { successors;
    heights;
    incoming_heights;
    diagnostics;
    unreachable = List.rev !unreachable;
    max_height }
