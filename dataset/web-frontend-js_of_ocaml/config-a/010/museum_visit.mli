type room = { id : string; name : string; theme : string; duration : int; opens : int; closes : int }
type session = { id : string; title : string; theme : string; room_id : string; starts : int; duration : int }
type stop = Room of string | Session of string
type mode = Planning | Visiting
type schedule = { stop : stop; arrival : int; wait : int; start_time : int; finish : int; issues : string list }
type outcome = Completed | Skipped
type history_entry = { stop : stop; outcome : outcome; actual_time : int }
type config = { rooms : room list; sessions : session list; entrance : string; transfers : (string * string * int) list; entry_time : int; exit_time : int }
val mount : Dom_html.element Js_of_ocaml.Js.t -> config -> unit
