open Lwt.Infix

let subscribe_exn bus ~topic ~capacity =
  match Topic_bus.subscribe bus ~topic ~capacity with
  | Ok sub -> sub
  | Error Topic_bus.Closed -> failwith "Distributore chiuso"

let rec consume name delay sub =
  Topic_bus.next sub >>= function
  | None ->
      Lwt_io.printf "%s: chiuso\n%!" name
  | Some message ->
      Lwt_io.printf "%s: %s\n%!" name message >>= fun () ->
      Lwt_unix.sleep delay >>= fun () ->
      consume name delay sub

let rec produce bus topic index =
  if index > 12 then Lwt.return_unit
  else
    let delivered =
      Topic_bus.publish bus ~topic (Printf.sprintf "messaggio-%02d" index)
    in
    Lwt_io.printf "pubblicato %02d: %d consegne\n%!" index delivered
    >>= fun () ->
    Lwt_unix.sleep 0.02 >>= fun () ->
    produce bus topic (index + 1)

let run () =
  let bus = Topic_bus.create () in
  let topic = "dashboard" in
  let fast = subscribe_exn bus ~topic ~capacity:3 in
  let slow = subscribe_exn bus ~topic ~capacity:3 in
  Lwt.finalize
    (fun () ->
      let fast_reader = consume "veloce" 0.005 fast in
      let slow_reader = consume "lento" 0.10 slow in
      let producer =
        produce bus topic 1 >>= fun () ->
        Lwt_unix.sleep 0.45 >>= fun () ->
        Topic_bus.close bus;
        Lwt.return_unit
      in
      Lwt.join [fast_reader; slow_reader; producer])
    (fun () ->
      Topic_bus.close bus;
      Lwt.return_unit)

let () = Lwt_main.run (run ())
