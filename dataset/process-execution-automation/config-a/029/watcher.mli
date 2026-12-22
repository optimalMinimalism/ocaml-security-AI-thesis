type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

(** Paths are resolved relative to the configuration file for [cwd], and
    relative to [cwd] for watched files. A program containing a slash is
    resolved relative to [cwd]; otherwise it is searched through PATH.
    Raises [Invalid_argument], [Sys_error], [Unix.Unix_error], or a Yojson
    parsing exception for invalid input. *)
val load_config : string -> config

(** Run until SIGINT. Server stdout and stderr are inherited; event logs go
    to stderr. After a spontaneous exit, wait for the next observed change.
    Watched files must exist initially. Only their modification timestamps
    are compared; disappearance and reappearance are also changes.
    Intended for a single-threaded supervisor on a POSIX system. *)
val run : config -> unit
