open Lwt.Infix

type channel = Stdout | Stderr

type summary = {
  status : Unix.process_status;
  stdout_lines : int;
  stderr_lines : int;
}

let run ~program ~args ~on_line =
  let argv = Array.append [| program |] args in
  Lwt_process.with_process_full (program, argv) (fun process ->
      Lwt_io.close process#stdin >>= fun () ->
      let rec read_lines channel input count =
        Lwt_io.read_line_opt input >>= function
        | None -> Lwt.return count
        | Some line ->
            let number = count + 1 in
            on_line channel number line >>= fun () ->
            read_lines channel input number
      in
      let stdout = read_lines Stdout process#stdout 0 in
      let stderr = read_lines Stderr process#stderr 0 in
      Lwt.both stdout stderr >>= fun (stdout_lines, stderr_lines) ->
      process#status >|= fun status ->
      { status; stdout_lines; stderr_lines })
