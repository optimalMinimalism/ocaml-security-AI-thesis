type step_kind = To_intermediate | To_final | Unchanged

type step = {
  document : string;
  source : string;
  destination : string;
  kind : step_kind;
}

type position = {
  document : string;
  current_name : string;
  desired_name : string;
}

type plan = {
  directory : string;
  planned_steps : step list;
  initial : position list;
  mutable executed : bool;
}

type outcome = Completed | Interrupted of string

type report = {
  completed : step list;
  positions : position list;
  outcome : outcome;
}

let steps p = p.planned_steps
let initial_positions p = p.initial

let valid_name name =
  name <> "" && name <> "." && name <> ".."
  && not (String.contains name '/')
  && not (String.contains name '\000')

let error_of_unix operation argument = function
  | Unix.Unix_error (code, fn, arg) ->
      Printf.sprintf "%s %S: %s (%s %S)" operation argument
        (Unix.error_message code) fn arg
  | exn -> Printf.sprintf "%s %S: %s" operation argument (Printexc.to_string exn)

let entry_kind path =
  try Ok (Some (Unix.lstat path).Unix.st_kind) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> Ok None
  | exn -> Error (error_of_unix "Cannot inspect" path exn)

let prepare directory mappings =
  let ( let* ) result f = match result with Ok value -> f value | Error _ as e -> e in
  let sources = Hashtbl.create (List.length mappings) in
  let destinations = Hashtbl.create (List.length mappings) in
  let rec validate_names = function
    | [] -> Ok ()
    | (source, destination) :: rest ->
        if not (valid_name source) || not (valid_name destination) then
          Error (Printf.sprintf "Invalid simple filename in mapping %S -> %S" source destination)
        else if Hashtbl.mem sources source then
          Error (Printf.sprintf "Duplicate source: %S" source)
        else if Hashtbl.mem destinations destination then
          Error (Printf.sprintf "Duplicate destination: %S" destination)
        else begin
          Hashtbl.add sources source ();
          Hashtbl.add destinations destination ();
          validate_names rest
        end
  in
  let* () = validate_names mappings in
  let* directory_kind = entry_kind directory in
  let* () = match directory_kind with
    | Some Unix.S_DIR -> Ok ()
    | None -> Error (Printf.sprintf "Directory does not exist: %S" directory)
    | Some _ -> Error (Printf.sprintf "Not a directory: %S" directory)
  in
  let rec validate_sources = function
    | [] -> Ok ()
    | (source, _) :: rest ->
        let* kind = entry_kind (Filename.concat directory source) in
        (match kind with
         | Some Unix.S_REG -> validate_sources rest
         | None -> Error (Printf.sprintf "Source does not exist: %S" source)
         | Some _ -> Error (Printf.sprintf "Source is not a regular file: %S" source))
  in
  let* () = validate_sources mappings in
  let rec validate_destinations = function
    | [] -> Ok ()
    | (_, destination) :: rest ->
        let* kind = entry_kind (Filename.concat directory destination) in
        (match kind with
         | None -> validate_destinations rest
         | Some _ when Hashtbl.mem sources destination -> validate_destinations rest
         | Some _ -> Error (Printf.sprintf "Destination is occupied: %S" destination))
  in
  let* () = validate_destinations mappings in
  let reserved = Hashtbl.create (2 * List.length mappings + 1) in
  List.iter (fun (s, d) -> Hashtbl.replace reserved s (); Hashtbl.replace reserved d ()) mappings;
  let counter = ref 0 in
  let rec fresh () =
    let candidate = Printf.sprintf ".rename-plan-%d" !counter in
    incr counter;
    if Hashtbl.mem reserved candidate then fresh ()
    else
      let* kind = entry_kind (Filename.concat directory candidate) in
      match kind with
      | Some _ -> fresh ()
      | None -> Hashtbl.add reserved candidate (); Ok candidate
  in
  let rec build mappings first second unchanged positions =
    match mappings with
    | [] ->
        Ok { directory; planned_steps = List.rev first @ List.rev second @ List.rev unchanged;
             initial = List.rev positions; executed = false }
    | (source, destination) :: rest ->
        let pos = { document = source; current_name = source; desired_name = destination } in
        if source = destination then
          let step = { document = source; source; destination; kind = Unchanged } in
          build rest first second (step :: unchanged) (pos :: positions)
        else
          let* intermediate = fresh () in
          let a = { document = source; source; destination = intermediate; kind = To_intermediate } in
          let b = { document = source; source = intermediate; destination; kind = To_final } in
          build rest (a :: first) (b :: second) unchanged (pos :: positions)
  in
  build mappings [] [] [] []

let execute plan =
  if plan.executed then
    { completed = []; positions = plan.initial;
      outcome = Interrupted "This plan has already been executed; its current positions are not available from a second execution." }
  else begin
    plan.executed <- true;
    let positions = ref plan.initial in
    let completed = ref [] in
    let rec run = function
      | [] -> Completed
      | step :: rest ->
          let result =
            if step.kind = Unchanged then Ok ()
            else
              try
                Unix.rename (Filename.concat plan.directory step.source)
                  (Filename.concat plan.directory step.destination);
                Ok ()
              with exn -> Error (error_of_unix "Cannot rename" step.source exn)
          in
          match result with
          | Error message -> Interrupted message
          | Ok () ->
              positions := List.map (fun p ->
                if p.document = step.document then { p with current_name = step.destination } else p
              ) !positions;
              completed := step :: !completed;
              run rest
    in
    let outcome = run plan.planned_steps in
    { completed = List.rev !completed; positions = !positions; outcome }
  end
