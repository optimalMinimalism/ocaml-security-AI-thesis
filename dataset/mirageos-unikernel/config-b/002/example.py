#!/usr/bin/env python3
"""Collettore oppure trasmettitore di esempio, solo libreria standard."""
import socket
import sys
import time


def collect():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 9001))
        while True:
            data, _ = sock.recvfrom(65535)
            print(data.decode("utf-8"), flush=True)


def send():
    # Avviare questo comando subito dopo l'unikernel: tutti gli invii
    # iniziali devono cadere nella sua finestra zero.
    events = [
        (0.10, b"temperatura=20"),
        (0.20, b"temperatura=24"),
        (0.30, b"pressione=1000"),
        (0.40, b"pressione=1004"),
        (2.20, b"temperatura=30"),
        (2.30, b"pressione=990"),
    ]
    start = time.monotonic()
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        for offset, payload in events:
            time.sleep(max(0.0, start + offset - time.monotonic()))
            sock.sendto(payload, ("127.0.0.1", 9000))


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("collect", "send"):
        raise SystemExit("uso: python3 example.py collect|send")
    if sys.argv[1] == "collect":
        collect()
    else:
        send()
