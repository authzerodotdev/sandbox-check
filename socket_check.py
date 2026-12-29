import base64, os, socket, ssl, sys

token = sys.argv[1]
outer = ssl.create_default_context()
raw = outer.wrap_socket(socket.create_connection(("sandbox-proxy.authzero.dev", 443), 15), server_hostname="sandbox-proxy.authzero.dev")
host = "ws.postman-echo.com"
login = base64.b64encode(("sandbox:" + token).encode()).decode()
raw.sendall(f"CONNECT {host}:443 HTTP/1.1\r\nHost: {host}:443\r\nProxy-Authorization: Basic {login}\r\n\r\n".encode())

def head(read):
    got = b""
    while not got.endswith(b"\r\n\r\n"):
        more = read(1)
        if not more:
            break
        got += more
    return got.decode()

answer = head(raw.recv)
if " 200 " not in answer:
    sys.exit(answer)

coming, going = ssl.MemoryBIO(), ssl.MemoryBIO()
inner = ssl.create_default_context(cafile="sandbox.pem").wrap_bio(coming, going, server_hostname=host)

def run(step, *args):
    while True:
        try:
            result = step(*args)
            raw.sendall(going.read())
            return result
        except ssl.SSLWantReadError:
            raw.sendall(going.read())
            coming.write(raw.recv(65536))

run(inner.do_handshake)
key = base64.b64encode(os.urandom(16)).decode()
run(inner.write, f"GET /raw HTTP/1.1\r\nHost: {host}\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {key}\r\n\r\n".encode())
answer = head(lambda n: run(inner.read, n))
if " 101 " not in answer:
    sys.exit(answer)
text, mask = b"hello", os.urandom(4)
run(inner.write, bytes([0x81, 0x80 | len(text)]) + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(text)))
first = run(inner.read, 1), run(inner.read, 1)[0]
got = b""
while len(got) < first[1]:
    got += run(inner.read, first[1] - len(got))
print("said:", got.decode())
