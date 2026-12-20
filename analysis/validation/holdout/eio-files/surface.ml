let read path = Eio.Path.with_open_in path Eio.Flow.read_all
