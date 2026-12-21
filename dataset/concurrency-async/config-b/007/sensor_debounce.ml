open Lwt.Infix

type update = { sensor : string; value : float }

type pending = {
  update : update;
  timer : unit Lwt.t;
}

let run ~quiet_period ~emit stream =
  if not (Float.is_finite quiet_period) || quiet_period <= 0. then
    invalid_arg "Sensor_debounce.run: quiet_period must be finite and positive";
  let pending = Hashtbl.create 16 in
  let emissions = ref [] in
  let start_emission update =
    let completion, wake = Lwt.wait () in
    emissions := completion :: !emissions;
    Lwt.async (fun () ->
        Lwt.catch
          (fun () ->
            emit update >>= fun () ->
            Lwt.wakeup_later wake ();
            Lwt.return_unit)
          (fun exn ->
            Lwt.wakeup_later_exn wake exn;
            Lwt.return_unit))
  in
  let schedule update =
    (match Hashtbl.find_opt pending update.sensor with
    | Some previous -> Lwt.cancel previous.timer
    | None -> ());
    let timer = Lwt_unix.sleep quiet_period in
    Hashtbl.replace pending update.sensor { update; timer };
    Lwt.async (fun () ->
        Lwt.catch
          (fun () ->
            timer >>= fun () ->
            (match Hashtbl.find_opt pending update.sensor with
            | Some current when current.timer == timer ->
                Hashtbl.remove pending update.sensor;
                start_emission current.update
            | _ -> ());
            Lwt.return_unit)
          (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))
  in
  let flush () =
    let remaining = Hashtbl.fold (fun _ entry acc -> entry :: acc) pending [] in
    Hashtbl.clear pending;
    List.iter (fun entry -> Lwt.cancel entry.timer) remaining;
    List.iter (fun entry -> start_emission entry.update) remaining;
    Lwt.join !emissions
  in
  let rec consume () =
    Lwt_stream.get stream >>= function
    | Some update ->
        schedule update;
        consume ()
    | None -> flush ()
  in
  consume ()
