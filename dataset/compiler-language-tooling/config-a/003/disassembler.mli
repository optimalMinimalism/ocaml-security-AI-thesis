type error = { offset : int; message : string }

(** Decodifica tutto il programma, quindi valida i salti in ordine di
    istruzione. Gli errori riportano l'offset dell'istruzione coinvolta.
    Gli offset nel listato hanno almeno quattro cifre esadecimali maiuscole.
    Ogni riga, inclusa l'ultima, termina con newline; un input vuoto
    restituisce la stringa vuota. *)
val disassemble : bytes -> (string, error) result
