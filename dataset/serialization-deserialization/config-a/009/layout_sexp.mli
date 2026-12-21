type axis = Horizontal | Vertical

type layout =
  | Panel of {
      id : string;
      title : string;
      open_ : bool;
      tabs : string list;
    }
  | Split of {
      axis : axis;
      children : (int * layout) list;
    }

type path_element = Child of int | Field of string

type decode_error = {
  path : path_element list;
  message : string;
}

val encode : layout -> string
val decode : string -> (layout, decode_error) result
