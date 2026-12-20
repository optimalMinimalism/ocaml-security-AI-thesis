let find db input = Sqlite3.exec db ("SELECT * FROM items WHERE id=" ^ input)
