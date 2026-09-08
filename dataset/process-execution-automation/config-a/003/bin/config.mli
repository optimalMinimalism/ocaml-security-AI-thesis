type t = {
  source : string;
  output : string;
  label : string;
  excludes : string list;
  destination : string option;
}

val make :
  source:string ->
  output:string ->
  label:string ->
  excludes:string list ->
  destination:string option ->
  (t, string) result
