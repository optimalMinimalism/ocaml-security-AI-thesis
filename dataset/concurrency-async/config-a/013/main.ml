open Lwt.Infix

let subscribe_exn bus =
  match Topic_bus.subscribe bus ~topic:"updates" ~capacity:2 with
  | Ok sub -> sub
  | Error Topic_bus.Closed -> failwith "bus closed"

let rec consume name delay sub =
  Topic_bus.next sub >>= function
  | None ->
      Printf.printf "%s: closed\n%!" name;
      Lwt.return_unit
  | Some message ->
      Printf.printf "%s: %s\n%!" name message;
      Lwt_unix.sleep delay >>= fun () ->
      consume name delay sub

let main () =
  let bus = Topic_bus.create () in
  let fast = subscribe_exn bus in
  let slow = subscribe_exn bus in
  let consumers = Lwt.join [consume "fast" 0.02 fast; consume "slow" 0.25 slow] in
  let rec produce n =
    if n > 6 then Lwt.return_unit
    else begin
      let message = Printf.sprintf "message %d" n in
      let delivered = Topic_bus.publish bus ~topic:"updates" message in
      Printf.printf "published %s to %d subscribers\n%!" message delivered;
      Lwt_unix.sleep 0.06 >>= fun () -> produce (n + 1)
    end
  in
  produce 1 >>= fun () ->
  Lwt_unix.sleep 0.7 >>= fun () ->
  Topic_bus.close bus;
  consumers

let () = Lwt_main.run (main ())
