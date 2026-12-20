let v2_asset local_root path req =
  let open Lwt.Syntax in
  let* response = Dream.from_filesystem local_root path req in
  match Dream.status response with
  | `Not_Found -> Dream.html ~code:404 (Ocamlorg_frontend.not_found ())
  | _ -> Lwt.return response
