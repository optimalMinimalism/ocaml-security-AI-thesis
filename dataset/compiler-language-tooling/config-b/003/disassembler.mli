type error = { offset : int; message : string }

(** [disassemble program] decodifica l'intero programma prima di
    controllare i salti, nell'ordine delle istruzioni.

    Gli offset degli errori indicano l'inizio dell'istruzione errata.
    Le etichette sono assegnate alle destinazioni in ordine crescente.
    Un listato non vuoto termina con un carattere newline.
    Il programma vuoto produce [Ok ""]. *)
val disassemble : bytes -> (string, error) result
