open Lwt.Infix

type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

type status = Pending | Completed of (float, string) result

let select ~timeout_s providers =
  if not (timeout_s > 0.) then invalid_arg "timeout_s must be strictly positive";
  match providers with
  | [] -> Lwt.return (All_failed [])
  | _ ->
      let providers = Array.of_list providers in
      let statuses = Array.make (Array.length providers) Pending in
      let result, resolver = Lwt.wait () in
      let finished = ref false in
      let decision_scheduled = ref false in
      let timed_out = ref false in
      (* Start the global timer before invoking any provider. *)
      let timer = Lwt_unix.sleep timeout_s in
      let requests =
        Array.map
          (fun provider ->
            Lwt.catch provider.fetch (fun exn ->
                Lwt.return (Error (Printexc.to_string exn))))
          providers
      in
      let cancel_pending () =
        Lwt.cancel timer;
        Array.iter Lwt.cancel requests
      in
      let finish outcome =
        if not !finished then begin
          finished := true;
          cancel_pending ();
          Lwt.wakeup_later resolver outcome
        end
      in
      let decide () =
        decision_scheduled := false;
        if not !finished then begin
          let winner = ref None in
          let pending = ref false in
          let errors = ref [] in
          Array.iteri
            (fun i status ->
              match status with
              | Pending -> pending := true
              | Completed (Ok price) ->
                  if !winner = None then
                    winner := Some (providers.(i).name, price)
              | Completed (Error message) ->
                  errors := (providers.(i).name, message) :: !errors)
            statuses;
          match !winner with
          | Some (name, price) -> finish (Winner (name, price))
          | None when !timed_out -> finish Timed_out
          | None when not !pending -> finish (All_failed (List.rev !errors))
          | None -> ()
        end
      in
      let schedule_decision () =
        if not !finished && not !decision_scheduled then begin
          decision_scheduled := true;
          Lwt.async (fun () -> Lwt.pause () >|= decide)
        end
      in
      Array.iteri
        (fun i request ->
          Lwt.on_any request
            (fun response ->
              statuses.(i) <- Completed response;
              schedule_decision ())
            (fun exn ->
              statuses.(i) <- Completed (Error (Printexc.to_string exn));
              schedule_decision ()))
        requests;
      Lwt.on_success timer (fun () ->
          timed_out := true;
          schedule_decision ());
      (* Use a cancelable proxy so cancellation by the caller stops all work. *)
      let proxy = Lwt.protected result in
      Lwt.on_cancel proxy (fun () ->
          if not !finished then begin
            finished := true;
            cancel_pending ()
          end);
      proxy
