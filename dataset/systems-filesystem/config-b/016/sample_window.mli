type window = { samples : (int64 * int) list; trailing_byte : bool }

(** [read ~path ~start ~count ~step] reads selected samples from the
    half-open window starting at [start] and containing [count] sample
    positions. The trailing-byte flag describes the whole file.

    The input must be a seekable, regular file. The result is based on its
    size at opening; concurrent modifications can cause a read error or
    inconsistent results. *)
val read :
  path:string -> start:int64 -> count:int -> step:int -> (window, string) result
