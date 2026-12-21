open Lwt.Infix

let get_subscription bus =
  match Topic_bus.subscribe bus ~topic:"updates" ~capacity:2 with
  | Ok sub -> sub
  | Error Topic_bus.Closed -> failwith "bus closed"

let rec consume name delay sub =
  Topic_bus.next sub >>= function
  | None -> Lwt_io.printf "%s: closed\n%!" name
  | Some message ->
      Lwt_io.printf "%s: %s\n%!" name message >>= fun () ->
      Lwt_unix.sleep delay >>= fun () ->
      consume name delay sub

let produce bus =
  let rec loop n =
    if n > 8 then Lwt.return_unit
    else begin
      let message = Printf.sprintf "message %d" n in
      let delivered = Topic_bus.publish bus ~topic:"updates" message in
      Lwt_io.printf "published %s to %d subscriptions\n%!" message delivered
      >>= fun () ->
      Lwt_unix.sleep 0.1 >>= fun () ->
      loop (n + 1)
    end
  in
  loop 1

let () =
  Lwt_main.run (
    let bus = Topic_bus.create () in
    let fast = get_subscription bus in
    let slow = get_subscription bus in
    let consumers = Lwt.join [consume "fast" 0.01 fast; consume "slow" 0.35 slow] in
    produce bus >>= fun () ->
    Lwt_unix.sleep 1.0 >>= fun () ->
    Topic_bus.close bus;
    consumers
  )
