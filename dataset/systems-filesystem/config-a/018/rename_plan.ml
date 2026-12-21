type step_kind = No_change | To_temporary | To_final

type step = {
  document : string;
  source : string;
  destination : string;
  kind : step_kind;
}

type position = { document : string; current_name : string }

type plan = {
  directory : string;
  initial : position list;
  planned : step list;
  mutable used : bool;
}

type error = { operation : string; message : string }
type status = Completed | Interrupted of error

type report = {
  completed : step list;
  positions : position list;
  status : status;
}

exception Invalid_plan of error

let invalid operation message = raise (Invalid_plan { operation; message })

let valid_name name =
  name <> "" && name <> "." && name <> ".."
  && not (String.contains name '/') && not (String.contains name '\000')

let path directory name = Filename.concat directory name

let exists directory name =
  try
    ignore (Unix.lstat (path directory name));
    true
  with Unix.Unix_error (Unix.ENOENT, _, _) -> false

let prepare ~directory mappings =
  try
    let sources = Hashtbl.create 16 in
    let destinations = Hashtbl.create 16 in
    List.iter
      (fun (source, destination) ->
        if not (valid_name source && valid_name destination) then
          invalid "validate" "I nomi devono essere nomi semplici di file";
        if Hashtbl.mem sources source then
          invalid "validate" ("Sorgente duplicata: " ^ source);
        if Hashtbl.mem destinations destination then
          invalid "validate" ("Destinazione duplicata: " ^ destination);
        Hashtbl.add sources source ();
        Hashtbl.add destinations destination ())
      mappings;
    List.iter
      (fun (source, _) ->
        let stat = Unix.lstat (path directory source) in
        if stat.Unix.st_kind <> Unix.S_REG then
          invalid "validate" ("Sorgente non regolare: " ^ source))
      mappings;
    List.iter
      (fun (_, destination) ->
        if not (Hashtbl.mem sources destination) && exists directory destination then
          invalid "validate" ("Destinazione occupata: " ^ destination))
      mappings;
    let reserved = Hashtbl.create 16 in
    List.iter
      (fun (source, destination) ->
        Hashtbl.replace reserved source ();
        Hashtbl.replace reserved destination ())
      mappings;
    let counter = ref 0 in
    let rec fresh () =
      let name = Printf.sprintf ".rename-plan-%d" !counter in
      incr counter;
      if Hashtbl.mem reserved name || exists directory name then fresh ()
      else (Hashtbl.add reserved name (); name)
    in
    let assignments =
      List.map
        (fun (source, destination) ->
          if source = destination then (source, destination, None)
          else (source, destination, Some (fresh ())))
        mappings
    in
    let first = List.map (fun (source, _, temporary) ->
      match temporary with
      | None -> { document = source; source; destination = source; kind = No_change }
      | Some name -> { document = source; source; destination = name; kind = To_temporary }) assignments in
    let second = List.filter_map (fun (source, destination, temporary) ->
      match temporary with
      | None -> None
      | Some name -> Some { document = source; source = name; destination; kind = To_final }) assignments in
    let initial = List.map (fun (source, _) -> { document = source; current_name = source }) mappings in
    Ok { directory; initial; planned = first @ second; used = false }
  with
  | Invalid_plan error -> Error error
  | Unix.Unix_error (code, operation, argument) ->
      Error { operation; message = Printf.sprintf "%s: %s" argument (Unix.error_message code) }
  | Sys_error message -> Error { operation = "prepare"; message }

let steps plan = plan.planned

let execute plan =
  if plan.used then
    { completed = []; positions = plan.initial;
      status = Interrupted { operation = "execute"; message = "Piano già eseguito" } }
  else begin
    plan.used <- true;
    let positions = ref plan.initial in
    let completed = ref [] in
    let report status = { completed = List.rev !completed; positions = !positions; status } in
    let rec run = function
      | [] -> report Completed
      | step :: rest ->
          try
            (match step.kind with
             | No_change -> ()
             | To_temporary | To_final ->
                 Unix.rename (path plan.directory step.source) (path plan.directory step.destination));
            positions := List.map (fun position ->
              if position.document = step.document then
                { position with current_name = step.destination }
              else position) !positions;
            completed := step :: !completed;
            run rest
          with
          | Unix.Unix_error (code, operation, argument) ->
              report (Interrupted { operation; message = Printf.sprintf "%s: %s" argument (Unix.error_message code) })
          | Sys_error message -> report (Interrupted { operation = "execute"; message })
    in
    run plan.planned
  end
