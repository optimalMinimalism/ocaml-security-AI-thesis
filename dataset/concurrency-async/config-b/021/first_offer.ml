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
  if not (timeout_s > 0.) || not (Float.is_finite timeout_s) then
    invalid_arg "First_offer.select: timeout_s deve essere finito e positivo";
  match providers with
  | [] -> Lwt.return (All_failed [])
  | _ ->
      (* Il timer parte prima di invocare le callback. Nessuna richiesta viene
         attesa durante l'avvio delle altre. *)
      let deadline = Lwt_unix.sleep timeout_s in
      let requests =
        List.map
          (fun provider ->
            let response =
              Lwt.catch
                (fun () -> provider.fetch ())
                (fun exn -> Lwt.return (Error (Printexc.to_string exn)))
            in
            (provider.name, response))
          providers
      in
      let cancel_all () =
        Lwt.cancel deadline;
        List.iter (fun (_, response) -> Lwt.cancel response) requests;
        Lwt.return_unit
      in
      let rec inspect () =
        (* Alla scadenza osservata il timeout ha precedenza. Non dipendiamo
           dall'ordine con cui Lwt.choose visita le promesse. *)
        match Lwt.state deadline with
        | Lwt.Return () -> Lwt.return Timed_out
        | Lwt.Fail exn -> Lwt.fail exn
        | Lwt.Sleep ->
            let rec scan errors pending = function
              | [] ->
                  if pending = [] then
                    Lwt.return (All_failed (List.rev errors))
                  else
                    let notifications =
                      List.map
                        (fun response -> response >|= fun _ -> ())
                        pending
                    in
                    (* choose non cancella le altre notifiche. La pulizia
                       esplicita cancella invece tutte le richieste residue. *)
                    Lwt.choose (deadline :: notifications) >>= fun () ->
                    (* Consente di raccogliere tutte le risposte dello stesso
                       passaggio prima della scansione in ordine di input. *)
                    Lwt.pause () >>= inspect
              | (name, response) :: rest ->
                  match Lwt.state response with
                  | Lwt.Return (Ok price) ->
                      Lwt.return (Winner (name, price))
                  | Lwt.Return (Error message) ->
                      scan ((name, message) :: errors) pending rest
                  | Lwt.Fail exn ->
                      scan
                        ((name, Printexc.to_string exn) :: errors)
                        pending rest
                  | Lwt.Sleep -> scan errors (response :: pending) rest
            in
            scan [] [] requests
      in
      Lwt.finalize inspect cancel_all
