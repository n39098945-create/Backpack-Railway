#!/usr/bin/env python3
"""ssh ProxyCommand through NaiveProxy: HTTPS CONNECT, then copy stdin/stdout.

connect.py <server-ip> <sni-domain> <insecure 0|1> <host> <port>   (credentials in NAIVE_AUTH=user:pass)
"""
import base64, os, socket, ssl, sys, threading

ip, sni, insecure, host, port = sys.argv[1:6]
ctx = ssl.create_default_context()
if insecure == "1":
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
ctx.set_alpn_protocols(["http/1.1"])
tls = ctx.wrap_socket(socket.create_connection((ip, 443), timeout=30), server_hostname=sni)
auth = base64.b64encode(os.environ["NAIVE_AUTH"].encode()).decode()
tls.sendall(f"CONNECT {host}:{port} HTTP/1.1\r\nHost: {host}:{port}\r\nProxy-Authorization: Basic {auth}\r\n\r\n".encode())
head = b""
while b"\r\n\r\n" not in head:
    chunk = tls.recv(1)
    if not chunk:
        sys.exit("proxy closed the connection")
    head += chunk
if head.split()[1] != b"200":
    sys.exit("proxy refused CONNECT: " + head.split(b"\r\n")[0].decode(errors="replace"))
tls.settimeout(None)


def upstream():
    while data := os.read(0, 16384):
        tls.sendall(data)


threading.Thread(target=upstream, daemon=True).start()
while data := tls.recv(16384):
    os.write(1, data)
