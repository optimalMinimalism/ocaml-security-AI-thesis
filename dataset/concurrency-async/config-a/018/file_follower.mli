type handle = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

val start :
  path:string ->
  interval:float ->
  on_line:(string -> unit Lwt.t) ->
  handle
