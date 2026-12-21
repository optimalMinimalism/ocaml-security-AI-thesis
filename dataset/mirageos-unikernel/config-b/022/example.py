#!/usr/bin/env python3
"""Eseguire mentre il servizio Unix e' in ascolto su localhost:9000."""
import socket
import time

with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    sock.settimeout(3)
    sock.connect(("127.0.0.1", 9000))

    def request(command):
        sock.send(command.encode("utf-8"))
        response = sock.recv(65535).decode("utf-8").rstrip("\n")
        print("> " + command, flush=True)
        print(response, flush=True)
        return response

    request("LISTA")
    first = request("PRENOTA pc1 alice 30")
    assert first.startswith("OK PRENOTA "), first
    identifier = first.split()[2]
    request("PRENOTA pc1 bob 5")
    request("LISTA")
    request("RILASCIA " + identifier)
    request("RILASCIA " + identifier)
    second = request("PRENOTA pc2 bob 2")
    assert second.startswith("OK PRENOTA "), second
    expired_identifier = second.split()[2]
    request("LISTA")
    time.sleep(2.2)
    request("LISTA")
    request("RILASCIA " + expired_identifier)
