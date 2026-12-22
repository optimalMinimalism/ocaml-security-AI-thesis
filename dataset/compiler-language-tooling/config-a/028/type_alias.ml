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
  parameters : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias
  | Wrong_arity of { expected : int; actual : int }
  | Undeclared_parameter
  | Cyclic_dependency of string list

type diagnostic = {
  name : string;
  chain : string list;
  kind : diagnostic_kind;
}

let normalize declarations requests =
  let declarations = Array.of_list declarations in
  let count = Array.length declarations in
  let by_name = Hashtbl.create (max 1 count) in
  Array.iteri (fun i d -> Hashtbl.add by_name d.name i) declarations;
  let find name = Hashtbl.find_opt by_name name in
  let local = Array.make count [] in
  let edges = Array.make count [] in
  Array.iteri
    (fun i d ->
      let errors = ref [] in
      let references = ref [] in
      let report name chain kind =
        errors := { name; chain; kind } :: !errors
      in
      let rec visit chain = function
        | Int | Bool -> ()
        | Param name ->
            if not (List.mem name d.parameters) then
              report name chain Undeclared_parameter
        | Product types -> List.iter (visit chain) types
        | List item -> visit chain item
        | Arrow (argument, result) ->
            visit chain argument;
            visit chain result
        | Alias (name, arguments) ->
            let chain = chain @ [name] in
            (match find name with
             | None -> report name chain Unknown_alias
             | Some j ->
                 references := j :: !references;
                 let expected = List.length declarations.(j).parameters in
                 let actual = List.length arguments in
                 if expected <> actual then
                   report name chain (Wrong_arity { expected; actual }));
            List.iter (visit chain) arguments
      in
      visit [d.name] d.body;
      local.(i) <- List.rev !errors;
      edges.(i) <- List.rev !references)
    declarations;
  (* Tarjan's algorithm, with roots and edges in source order. *)
  let indices = Array.make count (-1) in
  let low = Array.make count 0 in
  let on_stack = Array.make count false in
  let stack = Stack.create () in
  let next = ref 0 in
  let components = ref [] in
  let rec connect v =
    indices.(v) <- !next;
    low.(v) <- !next;
    incr next;
    Stack.push v stack;
    on_stack.(v) <- true;
    List.iter
      (fun w ->
        if indices.(w) = -1 then begin
          connect w;
          low.(v) <- min low.(v) low.(w)
        end else if on_stack.(w) then
          low.(v) <- min low.(v) indices.(w))
      edges.(v);
    if low.(v) = indices.(v) then begin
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
  for i = 0 to count - 1 do
    if indices.(i) = -1 then connect i
  done;
  let cycle_for = Array.make count None in
  let cycle_report = Array.make count None in
  List.iter
    (fun members ->
      match members with
      | [] -> ()
      | first :: rest ->
          if rest <> [] || List.mem first edges.(first) then begin
            let inside = Array.make count false in
            List.iter (fun i -> inside.(i) <- true) members;
            let active = Array.make count false in
            let rec search v reversed_path =
              active.(v) <- true;
              let rec choose = function
                | [] -> None
                | w :: tail ->
                    if not inside.(w) then choose tail
                    else if w = first then
                      Some (List.rev (first :: reversed_path))
                    else if active.(w) then choose tail
                    else
                      match search w (w :: reversed_path) with
                      | Some _ as answer -> answer
                      | None -> choose tail
              in
              let answer = choose edges.(v) in
              active.(v) <- false;
              answer
            in
            let path =
              match search first [first] with
              | Some indices ->
                  List.map (fun i -> declarations.(i).name) indices
              | None -> assert false
            in
            List.iter (fun i -> cycle_for.(i) <- Some path) members;
            cycle_report.(first) <- Some {
              name = declarations.(first).name;
              chain = path;
              kind = Cyclic_dependency path;
            }
          end)
    !components;
  let ( let* ) result f =
    match result with Ok value -> f value | Error error -> Error error
  in
  let rec expand chain environment typ =
    match typ with
    | Int | Bool -> Ok typ
    | Param name ->
        (match List.assoc_opt name environment with
         | Some replacement -> Ok replacement
         | None -> Ok typ)
    | Product types ->
        let* types = expand_many chain environment types in
        Ok (Product types)
    | List item ->
        let* item = expand chain environment item in
        Ok (List item)
    | Arrow (argument, result) ->
        let* argument = expand chain environment argument in
        let* result = expand chain environment result in
        Ok (Arrow (argument, result))
    | Alias (name, arguments) ->
        let context = chain @ [name] in
        (match find name with
         | None -> Error { name; chain = context; kind = Unknown_alias }
         | Some i ->
             let d = declarations.(i) in
             let expected = List.length d.parameters in
             let actual = List.length arguments in
             if expected <> actual then
               Error {
                 name;
                 chain = context;
                 kind = Wrong_arity { expected; actual };
               }
             else
               match local.(i), cycle_for.(i) with
               | error :: _, _ ->
                   Error { error with chain = chain @ error.chain }
               | [], Some path ->
                   Error {
                     name;
                     chain = context;
                     kind = Cyclic_dependency path;
                   }
               | [], None ->
                   let* arguments =
                     expand_many context environment arguments
                   in
                   let bindings = List.combine d.parameters arguments in
                   expand context bindings d.body)
  and expand_many chain environment = function
    | [] -> Ok []
    | typ :: tail ->
        let* typ = expand chain environment typ in
        let* tail = expand_many chain environment tail in
        Ok (typ :: tail)
  in
  let diagnostics = ref [] in
  let emit diagnostic = diagnostics := diagnostic :: !diagnostics in
  Array.iteri
    (fun i d ->
      List.iter emit local.(i);
      Option.iter emit cycle_report.(i);
      match local.(i), cycle_for.(i) with
      | [], None ->
          (* Local validation has already checked parameter scope. Keeping
             parameters free here checks all transitive dependencies. *)
          (match expand [d.name] [] d.body with
           | Ok _ -> ()
           | Error diagnostic -> emit diagnostic)
      | _ -> ())
    declarations;
  let results = List.map (expand [] []) requests in
  List.rev !diagnostics, results
