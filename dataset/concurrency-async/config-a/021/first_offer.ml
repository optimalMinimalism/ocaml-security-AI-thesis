open Lwt.Infix

type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

let snapshot tasks =
  List.map
    (fun (name, task) ->
      let answer =
        match Lwt.state task with
        | Lwt.Sleep -> None
        | Lwt.Return result -> Some result
        | Lwt.Fail exn -> Some (Error (Printexc.to_string exn))
      in
      (name, answer))
    tasks

let decide answers =
  let rec first_success = function
    | [] -> None
    | (name, Some (Ok price)) :: _ -> Some (Winner (name, price))
    | _ :: rest -> first_success rest
  in
  match first_success answers with
  | Some _ as winner -> winner
  | None ->
      let rec failures acc = function
        | [] -> Some (All_failed (List.rev acc))
        | (name, Some (Error message)) :: rest ->
            failures ((name, message) :: acc) rest
        | _ -> None
      in
      failures [] answers

let select ~timeout_s providers =
  if not (timeout_s > 0.) then
    invalid_arg "First_offer.select: timeout_s deve essere positivo";
  match providers with
  | [] -> Lwt.return (All_failed [])
  | _ ->
      let tasks_ref = ref [] in
      (* La scadenza parte prima dell'invocazione delle callback. Conserviamo
         una fotografia alla scadenza: risposte successive non possono vincere. *)
      let delay =
        if timeout_s = infinity then fst (Lwt.task ())
        else Lwt_unix.sleep timeout_s
      in
      let deadline = delay >|= fun () -> snapshot !tasks_ref in
      let tasks =
        List.map
          (fun provider ->
            let task =
              Lwt.catch
                (fun () -> provider.fetch ())
                (fun exn -> Lwt.return (Error (Printexc.to_string exn)))
            in
            (provider.name, task))
          providers
      in
      tasks_ref := tasks;
      let rec arbitrate () =
        match Lwt.state deadline with
        | Lwt.Return answers ->
            Lwt.return
              (match decide answers with
               | Some outcome -> outcome
               | None -> Timed_out)
        | Lwt.Fail exn -> Lwt.fail exn
        | Lwt.Sleep ->
            match decide (snapshot tasks) with
            | Some outcome -> Lwt.return outcome
            | None -> await_change ()
      and await_change () =
        (* Non includere fallimenti già pronti: provocherebbero risvegli inutili.
           choose non cancella le altre promesse quando una si risolve. *)
        let pending =
          List.filter_map
            (fun (_, task) ->
              match Lwt.state task with
              | Lwt.Sleep -> Some (task >|= fun _ -> ())
              | Lwt.Return _ | Lwt.Fail _ -> None)
            tasks
        in
        Lwt.choose ((deadline >|= fun _ -> ()) :: pending) >>= fun () ->
        (* Lascia terminare il giro corrente prima della scansione ordinata. *)
        Lwt.pause () >>= arbitrate
      in
      Lwt.finalize
        (fun () -> Lwt.pause () >>= arbitrate)
        (fun () ->
          List.iter (fun (_, task) -> Lwt.cancel task) tasks;
          Lwt.cancel deadline;
          Lwt.return_unit)
