let connect hostname = Http_client.connect ~hostname ~verify_peer:true ~verify_hostname:true ()
