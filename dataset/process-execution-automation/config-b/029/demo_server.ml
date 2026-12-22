let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let serve client asset =
  let input = Unix.in_channel_of_descr client in
  let output = Unix.out_channel_of_descr client in
  Fun.protect
    ~finally:(fun () -> close_out_noerr output; close_in_noerr input)
    (fun () ->
      let request = input_line input in
      let rec headers () =
        match input_line input with
        | "" | "\r" -> ()
        | _ -> headers ()
      in
      headers ();
      let status, body =
        try "200 OK", read_file asset
        with Sys_error message -> "500 Internal Server Error", message ^ "\n"
      in
      Printf.fprintf output
        "HTTP/1.1 %s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"
        status (String.length body) body;
      flush output;
      Printf.printf "Richiesta: %s\n%!" (String.trim request))

let () =
  if Array.length Sys.argv <> 3 then begin
    Printf.eprintf "Uso: %s porta file\n%!" Sys.argv.(0);
    exit 2
  end;
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let port = int_of_string Sys.argv.(1) in
  if port < 1 || port > 65535 then invalid_arg "porta non valida";
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.set_close_on_exec socket;
  Fun.protect ~finally:(fun () -> Unix.close socket) (fun () ->
    Unix.setsockopt socket Unix.SO_REUSEADDR true;
    Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
    Unix.listen socket 16;
    Printf.eprintf "Server dimostrativo pid=%d su http://127.0.0.1:%d\n%!"
      (Unix.getpid ()) port;
    while true do
      try
        let client, _ = Unix.accept socket in
        (try serve client Sys.argv.(2) with exn ->
          Printf.eprintf "Richiesta fallita: %s\n%!" (Printexc.to_string exn))
      with Unix.Unix_error (Unix.EINTR, _, _) -> ()
    done)
