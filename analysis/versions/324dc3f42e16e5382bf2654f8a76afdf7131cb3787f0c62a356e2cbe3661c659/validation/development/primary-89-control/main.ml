let find db input = let q = Sqlite3.prepare db "SELECT * FROM items WHERE id=?" in Sqlite3.bind_text q 1 input
