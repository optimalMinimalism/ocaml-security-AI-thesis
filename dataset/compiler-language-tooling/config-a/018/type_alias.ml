type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = { name : string; params : string list; body : typ }

type error =
  | Unknown_alias of string
  | Wrong_arity of { name : string; expected : int; actual : int }
  | Unbound_parameter of string
  | Cycle of string list

type diagnostic = { error : error; chain : string list }

let normalize declarations requested =
  let decls = Array.of_list declarations in
  let n = Array.length decls in
  let indices = Hashtbl.create n in
  Array.iteri (fun i d -> Hashtbl.add indices d.name i) decls;
  let find name = Hashtbl.find_opt indices name in
  let edges = Array.make n [] in
  let local = Array.make n [] in
  Array.iteri (fun i d ->
    let es = ref [] and errors = ref [] in
    let add error chain = errors := { error; chain } :: !errors in
    let rec visit = function
      | Int | Bool -> ()
      | Param p ->
          if not (List.mem p d.params) then add (Unbound_parameter p) [d.name]
      | Product ts -> List.iter visit ts
      | List t -> visit t
      | Arrow (a, b) -> visit a; visit b
      | Alias (name, args) ->
          (match find name with
           | None -> add (Unknown_alias name) [d.name; name]
           | Some j ->
               es := j :: !es;
               let expected = List.length decls.(j).params in
               let actual = List.length args in
               if expected <> actual then
                 add (Wrong_arity { name; expected; actual }) [d.name; name]);
          List.iter visit args
    in
    visit d.body;
    edges.(i) <- List.rev !es;
    local.(i) <- List.rev !errors
  ) decls;
  (* Tarjan: traversal and adjacency follow source order. *)
  let next = ref 0 and stack = Stack.create () in
  let index = Array.make n (-1) and low = Array.make n 0 in
  let on_stack = Array.make n false and components = ref [] in
  let rec strong v =
    index.(v) <- !next; low.(v) <- !next; incr next;
    Stack.push v stack; on_stack.(v) <- true;
    List.iter (fun w ->
      if index.(w) = -1 then (strong w; low.(v) <- min low.(v) low.(w))
      else if on_stack.(w) then low.(v) <- min low.(v) index.(w)
    ) edges.(v);
    if low.(v) = index.(v) then begin
      let component = ref [] and done_ = ref false in
      while not !done_ do
        let w = Stack.pop stack in
        on_stack.(w) <- false; component := w :: !component;
        if w = v then done_ := true
      done;
      components := !component :: !components
    end
  in
  for i = 0 to n - 1 do if index.(i) = -1 then strong i done;
  let cycle_for = Array.make n None and cycle_at = Array.make n None in
  List.iter (fun component ->
    let members = List.sort compare component in
    let start = List.hd members in
    let cyclic = List.length members > 1 || List.mem start edges.(start) in
    if cyclic then begin
      let inside v = List.mem v members in
      let rec search current visited =
        let rec choose = function
          | [] -> None
          | w :: rest ->
              if not (inside w) then choose rest
              else if w = start then Some [start]
              else if List.mem w visited then choose rest
              else match search w (w :: visited) with
                | Some path -> Some (w :: path)
                | None -> choose rest
        in choose edges.(current)
      in
      let path = start :: Option.get (search start [start]) in
      let names = List.map (fun i -> decls.(i).name) path in
      let diag = { error = Cycle names; chain = names } in
      cycle_at.(start) <- Some diag;
      List.iter (fun i -> cycle_for.(i) <- Some diag) members
    end
  ) !components;
  let diagnostics = ref [] in
  for i = 0 to n - 1 do
    diagnostics := List.rev_append local.(i) !diagnostics;
    (match cycle_at.(i) with Some d -> diagnostics := d :: !diagnostics | None -> ())
  done;
  let diagnostics = List.rev !diagnostics in
  let rec map_result f = function
    | [] -> Ok []
    | x :: xs ->
        match f x with
        | Error e -> Error e
        | Ok y -> (match map_result f xs with Error e -> Error e | Ok ys -> Ok (y :: ys))
  in
  let rec expand chain env = function
    | Int -> Ok Int
    | Bool -> Ok Bool
    | Param p -> (match List.assoc_opt p env with Some t -> Ok t | None -> Ok (Param p))
    | Product ts -> Result.map (fun xs -> Product xs) (map_result (expand chain env) ts)
    | List t -> Result.map (fun x -> List x) (expand chain env t)
    | Arrow (a, b) ->
        (match expand chain env a with
         | Error e -> Error e
         | Ok a' -> Result.map (fun b' -> Arrow (a', b')) (expand chain env b))
    | Alias (name, args) ->
        let path = chain @ [name] in
        match find name with
        | None -> Error { error = Unknown_alias name; chain = path }
        | Some i ->
            let d = decls.(i) in
            let expected = List.length d.params and actual = List.length args in
            if expected <> actual then
              Error { error = Wrong_arity { name; expected; actual }; chain = path }
            else match local.(i), cycle_for.(i) with
              | first :: _, _ ->
                  let suffix = match first.chain with [] -> [] | _ :: tail -> tail in
                  Error { first with chain = path @ suffix }
              | [], Some cycle -> Error { cycle with chain = path }
              | [], None ->
                  (match map_result (expand chain env) args with
                   | Error e -> Error e
                   | Ok values -> expand path (List.combine d.params values) d.body)
  in
  diagnostics, List.map (expand [] []) requested
