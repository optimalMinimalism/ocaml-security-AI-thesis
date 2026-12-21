type op = Add | Sub | Mul

type expr = { op : op; left : string; right : string }

type instruction =
  | Copy of string * string
  | Const of string * int
  | Binary of string * op * string * string

type block = {
  id : string;
  successors : string list;
  instructions : instruction list;
}

type program = { entry : string; blocks : block list }

type block_result = {
  id : string;
  available_in : expr list;
  available_out : expr list;
}

type occurrence = { block : string; index : int; expr : expr }

type report = {
  universe : expr list;
  blocks : block_result list;
  repeated : occurrence list;
}

val analyze : program -> report
(** Computes available expressions on reachable blocks. Raises [Invalid_argument]
    for duplicate block IDs or references to nonexistent blocks. *)
