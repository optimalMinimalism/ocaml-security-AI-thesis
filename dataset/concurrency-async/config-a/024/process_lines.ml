open Lwt.Infix

type channel = Stdout | Stderr

type summary = {
  status : Unix.process_status;
  stdout_lines : int;
  stderr_lines : int;
}

let read_lines ~channel ~on_line input =
  let rec loop count =
    Lwt_io.read_line_opt input >>= function
    | None -> Lwt.return count
    | Some line ->
        let number = count + 1 in
        on_line channel number line >>= fun () ->
        loop number
  in
  loop 0

let run ~program ~args ~on_line =
  Lwt.catch
    (fun () ->
      let argv = Array.append [| program |] args in
      Lwt_process.with_process_full (program, argv) (fun process ->
          Lwt_io.close process#stdin >>= fun () ->
          let stdout = read_lines ~channel:Stdout ~on_line process#stdout in
          let stderr = read_lines ~channel:Stderr ~on_line process#stderr in
          Lwt.both stdout stderr >>= fun (stdout_lines, stderr_lines) ->
          process#status >|= fun status ->
          { status; stdout_lines; stderr_lines }))
    Lwt.fail
