open Lwt.Infix

type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

let select ~timeout_s providers =
  if not (timeout_s > 0.0) then
    invalid_arg "First_offer.select: timeout_s must be positive";
  match providers with
  | [] -> Lwt.return (All_failed [])
  | _ ->
      (* Start the global timer before invoking any provider. *)
      let timer = Lwt_unix.sleep timeout_s in
      let tasks =
        List.map
          (fun provider ->
            let task =
              Lwt.catch
                (fun () -> provider.fetch ())
                (function
                  | Lwt.Canceled -> Lwt.fail Lwt.Canceled
                  | exn -> Lwt.return (Error (Printexc.to_string exn)))
            in
            (provider.name, task))
          providers
      in
      let cancel_all () =
        Lwt.cancel timer;
        List.iter (fun (_, task) -> Lwt.cancel task) tasks
      in
      let rec decide () =
        (* Yield once so callbacks scheduled in this event-loop turn can settle. *)
        Lwt.pause () >>= fun () ->
        let rec scan errors pending = function
          | [] ->
              if pending then None else Some (All_failed (List.rev errors))
          | (name, task) :: rest ->
              match Lwt.state task with
              | Lwt.Return (Ok price) -> Some (Winner (name, price))
              | Lwt.Return (Error error) -> scan ((name, error) :: errors) pending rest
              | Lwt.Fail exn ->
                  scan ((name, Printexc.to_string exn) :: errors) pending rest
              | Lwt.Sleep -> scan errors true rest
        in
        match scan [] false tasks with
        | Some result -> Lwt.return result
        | None ->
            match Lwt.state timer with
            | Lwt.Return () -> Lwt.return Timed_out
            | Lwt.Fail exn -> Lwt.fail exn
            | Lwt.Sleep ->
                let waits =
                  List.filter_map
                    (fun (_, task) ->
                      match Lwt.state task with
                      | Lwt.Sleep -> Some (Lwt.protected task >|= fun _ -> ())
                      | _ -> None)
                    tasks
                in
                Lwt.choose (Lwt.protected timer :: waits) >>= decide
      in
      Lwt.finalize decide (fun () -> cancel_all (); Lwt.return_unit)
