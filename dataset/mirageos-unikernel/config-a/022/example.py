import socket
import time

with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as client:
    client.settimeout(3)

    def request(command):
        print('>', command)
        client.sendto(command.encode('utf-8'), ('127.0.0.1', 9000))
        payload, _ = client.recvfrom(65535)
        response = payload.decode('utf-8')
        print(response)
        return response

    request('LISTA')
    response = request('PRENOTA pc1 alice 30')
    assert response.startswith('OK PRENOTA '), response
    booking_id = response.split()[2]
    request('LISTA')
    request(f'RILASCIA {booking_id}')
    request(f'RILASCIA {booking_id}')
    request('LISTA')
    response = request('PRENOTA pc2 bob 1')
    assert response.startswith('OK PRENOTA '), response
    expired_id = response.split()[2]
    time.sleep(1.2)
    request('LISTA')
    request(f'RILASCIA {expired_id}')
    request('PRENOTA pc2 carla 10')
