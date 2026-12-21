let () =
  let mux_ref = ref None in
  let send id payload =
    (match payload with
     | "first" | "second" ->
         let delay = if payload = "first" then 0.2 else 0.1 in
         Lwt.async (fun () ->
           Lwt.bind (Lwt_unix.sleep delay) (fun () ->
             Option.iter (fun mux -> Request_mux.deliver mux id ("reply to " ^ payload)) !mux_ref;
             Lwt.return_unit))
     | _ -> ());
    Lwt.return (Ok ())
  in
  let mux = Request_mux.create ~send in
  mux_ref := Some mux;
  let show label = function
    | Ok response -> Printf.printf "%s: %s\n%!" label response
    | Error Request_mux.Timeout -> Printf.printf "%s: timeout\n%!" label
    | Error (Request_mux.Send_error message) -> Printf.printf "%s: send error: %s\n%!" label message
    | Error Request_mux.Closed -> Printf.printf "%s: closed\n%!" label
  in
  let call payload =
    Lwt.map (show payload) (Request_mux.request mux ~timeout:0.5 payload)
  in
  Lwt_main.run (Lwt.join [call "first"; call "second"; call "third"]);
  Request_mux.close mux
