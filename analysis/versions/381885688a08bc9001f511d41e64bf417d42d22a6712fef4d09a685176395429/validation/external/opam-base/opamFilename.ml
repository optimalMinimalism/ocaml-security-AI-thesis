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
    match sep with
    | `Unix -> Re.char '/'
    | `Windows -> Re.alt Re.[  char '\\'; char '/' ]
    | `Unspecified -> Re.str Filename.dir_sep
  in
  List.exists (String.equal Filename.parent_dir_name)
    Re.(split (compile sep) path)

