#!/usr/bin/env python3
"""Delete expired self-service environments created by new_env.sh (toil reduction).

Dry-run by default. Use --apply to actually delete. Run it from cron or a scheduled job.
Example: ./scripts/cleanup_envs.py --apply
"""
import argparse
import json
import subprocess
import sys
from datetime import datetime, timezone


def run(*cmd: str) -> str:
    return subprocess.run(cmd, check=True, capture_output=True, text=True).stdout


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--apply", action="store_true", help="delete (default: dry-run)")
    args = parser.parse_args()

    now = datetime.now(timezone.utc)
    namespaces = json.loads(run("kubectl", "get", "namespaces", "-l", "managed-by=new-env", "-o", "json"))["items"]

    expired = failed = 0
    for item in namespaces:
        name = item["metadata"]["name"]
        raw = item["metadata"].get("annotations", {}).get("expires-at")
        if not raw:
            print(f"SKIP {name}: no expires-at annotation")
            continue
        try:
            expires = datetime.strptime(raw, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        except ValueError:
            print(f"SKIP {name}: invalid expires-at {raw!r}")
            continue
        if expires > now:
            print(f"KEEP {name}: expires {raw}")
            continue

        expired += 1
        print(f"{'DELETE' if args.apply else 'WOULD DELETE'} {name}: expired {raw}")
        if args.apply:
            try:
                run("kubectl", "delete", "namespace", name, "--wait=false")
            except subprocess.CalledProcessError as exc:  # keep going with the other namespaces
                failed += 1
                print(f"ERROR {name}: {exc.stderr.strip()}")

    print(f"Done: {expired} expired of {len(namespaces)} managed namespaces, {failed} errors")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
