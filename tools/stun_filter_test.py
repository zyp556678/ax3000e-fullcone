#!/usr/bin/env python3
"""RFC 5780 NAT filtering-behaviour probe used for VERIFICATION.md.

Usage: python3 stun_filter_test.py [servers.txt]

A full-cone (endpoint-independent filtering) result shows reply_change_port
close to base: the server receives replies after changing the source IP+port.
"""
import concurrent.futures
import os
import socket
import struct
import sys

DEFAULT_LIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stun_servers.txt")
LIST = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_LIST
hosts = [x.strip() for x in open(LIST) if x.strip()]


def query(s, addr, change=0):
    body = b"" if not change else struct.pack("!HHI", 3, 4, change)
    pkt = struct.pack("!HHI", 1, len(body), 0x2112A442) + os.urandom(12) + body
    try:
        s.sendto(pkt, addr)
        s.settimeout(1.5)
        d, src = s.recvfrom(2048)
        typ = struct.unpack("!H", d[:2])[0]
        return typ, src
    except Exception:
        return None


def one(h):
    host, port = h.rsplit(":", 1)
    port = int(port)
    try:
        addr = socket.getaddrinfo(host, port, socket.AF_INET, socket.SOCK_DGRAM)[0][4]
    except Exception:
        return (h, "DNSFAIL")
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("0.0.0.0", 0))
    try:
        base = query(s, addr, 0)
        if not base:
            return (h, "NOBASE")
        c6 = query(s, addr, 6)
        c2 = query(s, addr, 2)
        return (h, addr, base, c6, c2)
    finally:
        s.close()


def main():
    with concurrent.futures.ThreadPoolExecutor(30) as ex:
        res = list(ex.map(one, hosts))

    print("total", len(hosts), "noanswer", sum(1 for x in res if len(x) == 2))
    for x in res:
        if len(x) > 2 and x[2][0] == 0x101:
            print(x)
    print(
        "SUMMARY",
        sum(1 for x in res if len(x) > 2 and x[2][0] == 0x101), "base;",
        sum(1 for x in res if len(x) > 4 and x[3]), "reply_change_ip_port;",
        sum(1 for x in res if len(x) > 4 and x[4]), "reply_change_port",
    )


if __name__ == "__main__":
    main()
