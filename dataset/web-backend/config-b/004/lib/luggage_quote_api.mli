type tariff = {
  hourly_cents : int;
  daily_cap_cents : int;
}

type config = {
  small : tariff;
  medium : tariff;
  large : tariff;
  discount_threshold : int;
  discount_percent : int;
}

(** La configurazione deve rispettare i vincoli specificati.
    Nessuna richiesta crea o registra prenotazioni. *)
val routes : config -> Dream.route list
