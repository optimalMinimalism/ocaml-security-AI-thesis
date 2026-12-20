(**************************************************************************)
(*                                                                        *)
(*    Copyright 2012-2020 OCamlPro                                        *)
(*    Copyright 2012 INRIA                                                *)
(*                                                                        *)
(*  All rights reserved. This file is distributed under the terms of the  *)
(*  GNU Lesser General Public License version 2.1, with the special       *)
(*  exception on linking described in the file LICENSE.                   *)
(*                                                                        *)
(**************************************************************************)
let might_escape ~sep path =
  let sep =
    let real_sep = function
      | `Unix -> Re.char '/'
      | `Windows -> Re.alt Re.[ char '\\'; char '/' ]
    in
    match sep with
    | `Unspecified when Sys.win32 -> real_sep `Windows
    | `Unspecified -> real_sep `Unix
    | `Unix | `Windows as sep -> real_sep sep
  in
  List.exists (String.equal Filename.parent_dir_name)
    Re.(split (compile sep) path)

