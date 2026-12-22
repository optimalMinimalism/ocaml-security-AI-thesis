type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = {
  name : string;
  params : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias of string
  | Arity_mismatch of { name : string; expected : int; actual : int }
  | Undeclared_parameter of { alias : string; parameter : string }
  | Cyclic_dependency of string list

type diagnostic = {
  kind : diagnostic_kind;
  chain : string list;
}

let rec string_of_typ = function
  | Int -> "int"
  | Bool -> "bool"
  | Param p -> "'" ^ p
  | Product ts -> "(" ^ String.concat " * " (List.map string_of_typ ts) ^ ")"
  | List t -> "list(" ^ string_of_typ t ^ ")"
  | Arrow (a, b) -> "(" ^ string_of_typ a ^ " -> " ^ string_of_typ b ^ ")"
  | Alias (name, args) ->
      name ^ "<" ^ String.concat ", " (List.map string_of_typ args) ^ ">"

let string_of_diagnostic d =
  let message =
    match d.kind with
    | Unknown_alias name -> "alias sconosciuto: " ^ name
    | Arity_mismatch { name; expected; actual } ->
        Printf.sprintf "arita' errata per %s: attesi %d argomenti, ricevuti %d"
          name expected actual
    | Undeclared_parameter { alias; parameter } ->
        Printf.sprintf "parametro non dichiarato %s nel corpo di %s"
          parameter alias
    | Cyclic_dependency names ->
        "dipendenza ciclica: " ^ String.concat " -> " names
  in
  match d.chain with
  | [] -> message
  | names -> message ^ " [catena: " ^ String.concat " -> " names ^ "]"

let ( let* ) result f =
  match result with Ok value -> f value | Error error -> Error error

let rec map_result f = function
  | [] -> Ok []
  | x :: xs ->
      let* y = f x in
      let* ys = map_result f xs in
      Ok (y :: ys)

let tail = function [] -> [] | _ :: xs -> xs

let normalize declarations requests =
  let declarations = Array.of_list declarations in
  let count = Array.length declarations in
  let names = Hashtbl.create (max 1 count) in
  Array.iteri (fun i d -> Hashtbl.add names d.name i) declarations;
  let local_errors = Array.make count [] in
  let edges = Array.make count [] in
  (* Ogni occorrenza sintattica viene visitata; gli archi ripetuti sono
     conservati, mantenendo esattamente l'ordine della visita. *)
  Array.iteri
    (fun i declaration ->
      let errors_rev = ref [] in
      let edges_rev = ref [] in
      let report kind chain =
        errors_rev := { kind; chain } :: !errors_rev
      in
      let rec visit chain = function
        | Int | Bool -> ()
        | Param parameter ->
            if not (List.mem parameter declaration.params) then
              report
                (Undeclared_parameter { alias = declaration.name; parameter })
                chain
        | Product types -> List.iter (visit chain) types
        | List t -> visit chain t
        | Arrow (a, b) -> visit chain a; visit chain b
        | Alias (name, args) ->
            let chain = chain @ [name] in
            (match Hashtbl.find_opt names name with
             | None -> report (Unknown_alias name) chain
             | Some target ->
                 edges_rev := target :: !edges_rev;
                 let expected = List.length declarations.(target).params in
                 let actual = List.length args in
                 if expected <> actual then
                   report (Arity_mismatch { name; expected; actual }) chain);
            List.iter (visit chain) args
      in
      visit [declaration.name] declaration.body;
      local_errors.(i) <- List.rev !errors_rev;
      edges.(i) <- List.rev !edges_rev)
    declarations;

  (* Tarjan: tutti gli archi sintattici, inclusi quelli di applicazioni
     con arita' errata, partecipano all'analisi delle componenti. *)
  let indices = Array.make count (-1) in
  let lowlink = Array.make count 0 in
  let on_stack = Array.make count false in
  let stack = Stack.create () in
  let next_index = ref 0 in
  let components = ref [] in
  let rec strong_connect v =
    indices.(v) <- !next_index;
    lowlink.(v) <- !next_index;
    incr next_index;
    Stack.push v stack;
    on_stack.(v) <- true;
    List.iter
      (fun w ->
        if indices.(w) = -1 then begin
          strong_connect w;
          lowlink.(v) <- min lowlink.(v) lowlink.(w)
        end else if on_stack.(w) then
          lowlink.(v) <- min lowlink.(v) indices.(w))
      edges.(v);
    if lowlink.(v) = indices.(v) then begin
      let members = ref [] in
      let finished = ref false in
      while not !finished do
        let w = Stack.pop stack in
        on_stack.(w) <- false;
        members := w :: !members;
        finished := w = v
      done;
      components := List.sort Int.compare !members :: !components
    end
  in
  for v = 0 to count - 1 do
    if indices.(v) = -1 then strong_connect v
  done;
  let components =
    List.sort
      (fun a b -> Int.compare (List.hd a) (List.hd b))
      !components
  in
  let component_id = Array.make count (-1) in
  List.iteri
    (fun id members -> List.iter (fun v -> component_id.(v) <- id) members)
    components;

  (* Un percorso deterministico interno a una componente. La visita
     segue gli archi nell'ordine delle occorrenze nei corpi. *)
  let find_path id source target =
    let visited = Array.make count false in
    let rec search v =
      if v = target then Some [v]
      else if visited.(v) then None
      else begin
        visited.(v) <- true;
        let rec choose = function
          | [] -> None
          | w :: rest ->
              if component_id.(w) <> id then choose rest
              else
                match search w with
                | Some path -> Some (v :: path)
                | None -> choose rest
        in
        choose edges.(v)
      end
    in
    search source
  in
  let name_path path = List.map (fun v -> declarations.(v).name) path in
  let cycle_errors = Array.make count None in
  let blockers = Array.make count None in
  Array.iteri
    (fun i errors ->
      match errors with
      | first :: _ -> blockers.(i) <- Some first
      | [] -> ())
    local_errors;
  List.iteri
    (fun id members ->
      match members with
      | [] -> ()
      | anchor :: _ ->
          let cyclic =
            match members with
            | [_] -> List.mem anchor edges.(anchor)
            | _ -> true
          in
          if cyclic then begin
            let rec choose_cycle = function
              | [] -> assert false
              | neighbor :: rest ->
                  if component_id.(neighbor) <> id then choose_cycle rest
                  else
                    match find_path id neighbor anchor with
                    | Some path -> anchor :: path
                    | None -> choose_cycle rest
            in
            let cycle = choose_cycle edges.(anchor) in
            let representative = name_path cycle in
            let kind = Cyclic_dependency representative in
            cycle_errors.(anchor) <- Some { kind; chain = representative };
            List.iter
              (fun member ->
                if blockers.(member) = None then begin
                  let entry =
                    match find_path id member anchor with
                    | Some path -> path
                    | None -> assert false
                  in
                  blockers.(member) <-
                    Some { kind; chain = name_path (entry @ tail cycle) }
                end)
              members
          end)
    components;
  let diagnostics =
    let reversed = ref [] in
    for i = 0 to count - 1 do
      List.iter (fun error -> reversed := error :: !reversed) local_errors.(i);
      (match cycle_errors.(i) with
       | None -> ()
       | Some error -> reversed := error :: !reversed)
    done;
    List.rev !reversed
  in

  (* Gli argomenti sono normalizzati nell'ambiente del chiamante e poi
     inseriti come valori: nessuna cattura dei Param liberi e nessuna
     nuova sostituzione all'interno di un argomento gia' normalizzato. *)
  let rec expand environment chain = function
    | Int -> Ok Int
    | Bool -> Ok Bool
    | Param p ->
        (match List.assoc_opt p environment with
         | Some t -> Ok t
         | None -> Ok (Param p))
    | Product types ->
        let* types = map_result (expand environment chain) types in
        Ok (Product types)
    | List t ->
        let* t = expand environment chain t in
        Ok (List t)
    | Arrow (a, b) ->
        let* a = expand environment chain a in
        let* b = expand environment chain b in
        Ok (Arrow (a, b))
    | Alias (name, args) ->
        let chain = chain @ [name] in
        match Hashtbl.find_opt names name with
        | None -> Error { kind = Unknown_alias name; chain }
        | Some index ->
            let declaration = declarations.(index) in
            let expected = List.length declaration.params in
            let actual = List.length args in
            if expected <> actual then
              Error { kind = Arity_mismatch { name; expected; actual }; chain }
            else
              match blockers.(index) with
              | Some error ->
                  Error { error with chain = chain @ tail error.chain }
              | None ->
                  let* arguments = map_result (expand environment chain) args in
                  let bindings = List.combine declaration.params arguments in
                  expand bindings chain declaration.body
  in
  let results = List.map (expand [] []) requests in
  diagnostics, results
