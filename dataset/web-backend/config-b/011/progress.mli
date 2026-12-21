type episode = {
  id : string;
  title : string;
  duration_seconds : int;
}

val set_catalog : episode list -> unit
val routes : unit -> Dream.route list
