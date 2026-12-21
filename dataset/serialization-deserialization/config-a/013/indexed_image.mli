type image = {
  width : int;
  height : int;
  palette : (int * int * int) array;
  pixels : int array array;
}

val encode : image -> (string, string) result
val decode : string -> (image, string) result
