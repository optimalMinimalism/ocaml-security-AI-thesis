type ending = LF | CRLF

type outcome = {
  path : string;
  result : (int, string) result;
}

val convert :
  source:string ->
  destination:string ->
  ending:ending ->
  paths:string list ->
  outcome list
