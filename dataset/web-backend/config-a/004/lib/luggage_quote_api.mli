(** Importi espressi in centesimi. La configurazione iniziale deve essere valida. *)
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

(** Crea gli endpoint usando esclusivamente la configurazione ricevuta.
    Non registra prenotazioni e non modifica la configurazione. *)
val routes : config -> Dream.route list
