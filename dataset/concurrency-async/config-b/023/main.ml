open Lwt.Infix

let subscribe bus =
  match Topic_bus.subscribe bus ~topic:"dashboard" ~capacity:2 with
  | Ok subscription -> subscription
  | Error Topic_bus.Closed -> failwith "Distributore chiuso"

let rec consume name delay subscription =
  Topic_bus.next subscription >>= function
  | None -> Lwt_io.printf "%s: chiuso\n%!" name
  | Some message ->
      Lwt_io.printf "%s: %s\n%!" name message >>= fun () ->
      Lwt_unix.sleep delay >>= fun () ->
      consume name delay subscription

let rec produce bus number =
  if number > 8 then Lwt.return_unit
  else
    Lwt_unix.sleep 0.03 >>= fun () ->
    let delivered =
      Topic_bus.publish bus ~topic:"dashboard" (string_of_int number)
    in
    Lwt_io.printf "pubblicato %d: %d consegne\n%!" number delivered
    >>= fun () ->
    produce bus (number + 1)

let main () =
  let bus = Topic_bus.create () in
  Lwt.finalize
    (fun () ->
      let fast = subscribe bus in
      let slow = subscribe bus in
      let fast_reader = consume "veloce" 0.005 fast in
      let slow_reader = consume "lento" 0.15 slow in
      let producer =
        produce bus 1 >>= fun () ->
        Lwt_unix.sleep 0.6 >>= fun () ->
        Topic_bus.close bus;
        Lwt.return_unit
      in
      Lwt.join [fast_reader; slow_reader; producer])
    (fun () ->
      Topic_bus.close bus;
      Lwt.return_unit)

let () = Lwt_main.run (main ())
