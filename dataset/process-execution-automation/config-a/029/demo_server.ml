let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let () =
  let port = if Array.length Sys.argv > 1 then int_of_string Sys.argv.(1)
    else 8080 in
  (* Capture the resource at startup: its new contents appear after restart. *)
  let body = read_file "message.txt" in
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.set_close_on_exec socket;
  Unix.setsockopt socket Unix.SO_REUSEADDR true;
  Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  Unix.listen socket 16;
  Printf.printf "Demo HTTP: http://127.0.0.1:%d/ pid=%d\n%!"
    port (Unix.getpid ());
  Fun.protect ~finally:(fun () -> Unix.close socket) (fun () ->
    while true do
      let client, _ = Unix.accept socket in
      Unix.set_close_on_exec client;
      let output = Unix.out_channel_of_descr client in
      (try
         Fun.protect ~finally:(fun () -> close_out_noerr output) (fun () ->
           Printf.fprintf output
             "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"
             (String.length body) body;
           flush output);
         Printf.printf "Richiesta servita\n%!"
       with exn ->
         Printf.eprintf "demo_server: %s\n%!" (Printexc.to_string exn))
    done)
