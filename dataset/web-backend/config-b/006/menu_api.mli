type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

val routes : dish list -> Dream.route list
