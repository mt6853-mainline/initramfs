#!/usr/bin/env python3

import os
from pathlib import Path
import socket
import subprocess
import sys
import time


def free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def connect_with_retry(port, timeout=5.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            return socket.create_connection(("127.0.0.1", port), timeout=1.0)
        except OSError:
            time.sleep(0.05)
    raise RuntimeError("tcpshell did not start listening")


def main():
    if len(sys.argv) != 2:
        raise SystemExit(f"usage: {sys.argv[0]} /path/to/tcpshell")
    binary = Path(sys.argv[1]).resolve()
    if not binary.is_file():
        raise SystemExit(f"missing binary: {binary}")
    port = free_port()
    environment = os.environ.copy()
    environment["SHELL"] = "/bin/sh"
    child = subprocess.Popen([binary, str(port)], stderr=subprocess.PIPE,
                             stdout=subprocess.DEVNULL, env=environment)
    try:
        with connect_with_retry(port) as connection:
            connection.settimeout(5.0)
            connection.sendall(b"printf 'TCP_SHELL_OK:%s\\n' test; echo __RC:$?__\n")
            output = b""
            deadline = time.monotonic() + 5.0
            while b"__RC:0" not in output and time.monotonic() < deadline:
                chunk = connection.recv(4096)
                if not chunk:
                    break
                output += chunk
            if b"TCP_SHELL_OK:test" not in output or b"__RC:0" not in output:
                raise RuntimeError(f"unexpected shell output: {output!r}")
            connection.sendall(b"exit\n")
    finally:
        child.terminate()
        try:
            child.wait(timeout=3.0)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait(timeout=3.0)
    invalid = subprocess.run([binary, "70000"], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL)
    if invalid.returncode == 0:
        raise RuntimeError("invalid port was accepted")
    print("tcpshell test passed")


if __name__ == "__main__":
    main()
