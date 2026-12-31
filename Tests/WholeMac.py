"""Compare direct and Whole Mac routes without writing public addresses to disk.

Run with Happ disconnected and DrakeVPN disconnected. Select Australia as the
only direct rule, then connect when prompted. Requires a Swiss PaperVPN exit.
"""
import concurrent.futures
import ipaddress
import subprocess
import sys

targets = [
    ("Australian IP", "1.1.1.1", None, True),
    ("Australian IP with hostname", "one.one.one.one", "1.1.1.1", True),
    ("Default via DNS", "www.cloudflare.com", None, False),
    ("Default with pinned IP", "www.cloudflare.com", "104.16.123.96", False),
]


def run(*args):
    return subprocess.run(args, capture_output=True, text=True, timeout=14)


def route(ip):
    out = run("/sbin/route", "-n", "get", ip).stdout
    return next((line.split()[-1] for line in out.splitlines()
                 if line.strip().startswith("interface:")), "unknown")


def probe(item):
    _, host, pinned, _ = item
    cmd = ["/usr/bin/curl", "-q", "-4", "--http1.1", "--noproxy", "*",
           "--connect-timeout", "6", "--max-time", "12", "-fsS"]
    if pinned:
        cmd.extend(["--resolve", f"{host}:443:{pinned}"])
    result = run(*cmd, f"https://{host}/cdn-cgi/trace")
    if result.returncode:
        return None, f"curl error {result.returncode}"
    fields = dict(line.split("=", 1) for line in result.stdout.splitlines() if "=" in line)
    try:
        return ipaddress.ip_address(fields.get("ip")), fields["loc"]
    except (ValueError, KeyError):
        return None, "invalid response"


def measure():
    print("Interfaces for 1.1.1.1 and 104.16.123.96:", route("1.1.1.1"),
          route("104.16.123.96"), flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(targets)) as pool:
        return list(pool.map(probe, targets))


def check(baseline, current):
    ok = True
    for (label, _, _, bypass), (base, _), (addr, loc) in zip(targets, baseline, current):
        if addr is None or base is None:
            print("INCONCLUSIVE", label, loc if addr is None else "baseline missing")
            ok = False
            continue
        same = addr == base
        passed = same if bypass else not same and loc == "CH"
        print("PASS" if passed else "FAIL", label,
              "matches direct address" if same else "changed exit " + loc)
        ok &= passed
    return ok


if __name__ == "__main__":
    print("Checking direct baseline")
    baseline = measure()
    for target, (addr, loc) in zip(targets, baseline):
        print(target[0], "reachable" if addr else loc)
    while True:
        choice = input("Connect Whole Mac with Australia selected, then enter test, baseline, restore or quit: ").strip()
        if choice == "test":
            print("All routes verified" if check(baseline, measure()) else "Some checks did not pass")
        elif choice == "baseline":
            baseline = measure()
        elif choice == "restore":
            current = measure()
            restored = all(a is not None and a == b for (a, _), (b, _) in zip(baseline, current))
            print("Direct baseline restored" if restored else "Direct baseline changed or unavailable")
            sys.exit(0 if restored else 1)
        elif choice == "quit":
            break
