"""PR-only first-demand benchmark. The simulator shares the Mac's loopback interface."""

import json
import re
import statistics
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread


class NoBidHandler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        request = json.loads(body)
        ua = request.get("device", {}).get("ua")
        # Only a real auction request carrying the same user agent in both places
        # can produce the expected no-bid callback.
        valid = self.path == "/openrtb2/auction" and ua and ua == self.headers.get("User-Agent")
        self.send_response(204 if valid else 400)
        self.end_headers()

    def log_message(self, *args):
        pass


def measure_first_bid(udid, run_app, pairs=5):
    samples = {"cold": [], "cached": []}
    timeouts = dict.fromkeys(samples, 0)
    with ThreadingHTTPServer(("127.0.0.1", 0), NoBidHandler) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            for number in range(1, pairs + 1):
                for cache, times in samples.items():
                    result = run_app(udid, "CoreApp", f"--{cache}", "--bid", str(server.server_port))
                    match = re.search(r"^PREBID_BID (cold|cached) (\S+) (\d+)$", result.stdout, re.MULTILINE)
                    if result.returncode or not match or match[1] != cache:
                        raise RuntimeError(f"Invalid {cache} bid sample: {result.stdout} {result.stderr}")
                    elapsed = int(match[3]) / 1_000_000
                    print(f"{cache} bid {number}/{pairs}: {match[2]} in {elapsed:.3f} ms", file=sys.stderr)
                    if match[2] == "timeout":
                        timeouts[cache] += 1
                    elif match[2] == "ok":
                        times.append(elapsed)
                    else:
                        raise RuntimeError(f"Unexpected first bid result: {match[2]}")
        finally:
            server.shutdown()
            thread.join()

    rows = ["### Immediate first bid against a local HTTP 204 response",
            "", "| User agent | Median fetchDemand to no-bid callback | Timeouts |", "| --- | --- | --- |"]
    for cache, times in samples.items():
        if not times:
            raise ValueError(f"No successful {cache} bids")
        rows.append(f"| {cache.capitalize()} | {statistics.median(times):.2f} ms | {timeouts[cache]}/{pairs} |")
    return "\n".join(rows)
