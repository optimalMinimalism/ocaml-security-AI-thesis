open Lwt.Infix

let describe = function
  | Ok response -> response
  | Error Request_mux.Timeout -> "timeout"
  | Error (Request_mux.Send_error message) -> "send error: " ^ message
  | Error Request_mux.Closed -> "closed"

let main () =
  let mux_ref = ref None in
  let send id payload =
    let delay = match payload with "first" -> Some 0.2 | "second" -> Some 0.1 | _ -> None in
    Option.iter (fun seconds ->
      Lwt.async (fun () ->
        Lwt_unix.sleep seconds >|= fun () ->
        match !mux_ref with
        | Some mux -> Request_mux.deliver mux id ("reply to " ^ payload)
        | None -> ())) delay;
    Lwt.return (Ok ())
  in
  let mux = Request_mux.create ~send in
  mux_ref := Some mux;
  let first = Request_mux.request mux ~timeout:1.0 "first" in
  let second = Request_mux.request mux ~timeout:1.0 "second" in
  let third = Request_mux.request mux ~timeout:0.3 "third" in
  let report label promise =
    promise >|= fun result -> Printf.printf "%s: %s\n%!" label (describe result)
  in
  Lwt.join [report "first" first; report "second" second; report "third" third]
  >|= fun () -> Request_mux.close mux

let () = Lwt_main.run (main ())
