#!/usr/bin/env python3
"""Runs sample events through the rules of this module, with the matcher that AWS uses itself.

It needs Terraform, Java 17 and Maven, but no AWS account.
With --show it also prints the message of each alert.
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

from samples import EXPECTED_ROLE, samples

HERE = pathlib.Path(__file__).resolve().parent
MODULE = HERE.parent.parent
MAX_PATTERN = 2048  # characters, a limit of EventBridge


def read_module():
    """The patterns and messages, as Terraform works them out. These two files need no provider."""
    with tempfile.TemporaryDirectory() as folder:
        for file in ("alerts.tf", "variables.tf"):
            shutil.copy(MODULE / file, folder)
        out = subprocess.run(
            ["terraform", f"-chdir={folder}", "console", '-var=email_addresses=["security@example.com"]',
             f'-var=expected_role_arns=["{EXPECTED_ROLE}"]'],
            input="jsonencode({ patterns = local.patterns, messages = local.messages })",
            capture_output=True, text=True, check=False)
    if out.returncode:
        sys.exit(out.stderr)
    module = json.loads(json.loads(out.stdout))
    return module["patterns"], module["messages"]


def match(patterns, events):
    out = subprocess.run(
        [shutil.which("mvn") or "mvn", "-q", "-B", "-f", str(HERE), "compile", "exec:java"],
        input=json.dumps({"patterns": patterns, "events": events}), capture_output=True, text=True, check=False)
    if out.returncode:
        sys.exit(out.stdout + out.stderr)
    return [sorted(json.loads(line)) for line in out.stdout.splitlines()]


def value(event, path):
    """What EventBridge finds with a path such as $.detail.eventName."""
    for key in path.split(".")[1:]:
        event = event.get(key) if isinstance(event, dict) else None
    return event


def message(alert, event):
    found = {name: value(event, path) for name, path in alert["paths"].items()}
    return "\n".join(re.sub(r"<(\w+)>", lambda m: str(found[m[1]] or ""), line) for line in alert["lines"])


def main():
    patterns, messages = read_module()
    whats, events, expected = zip(*samples())
    problems = []

    results = match(patterns, events)
    if len(results) != len(events):
        sys.exit(f"{len(events)} events, but {len(results)} results")
    for what, alerts, wanted in zip(whats, results, expected):
        good = alerts == sorted(wanted)
        print(f"{'PASS' if good else 'FAIL'}  {what}: {', '.join(alerts) or 'no alert'}")
        if not good:
            problems.append(f"{what}: expected {', '.join(wanted) or 'no alert'}")

    for name, pattern in patterns.items():
        raised = [event for event, alerts in zip(events, expected) if name in alerts]
        if not raised:
            problems.append(f"{name}: no sample event raises it")
            continue
        if (size := len(json.dumps(pattern, separators=(",", ":")))) > MAX_PATTERN:
            problems.append(f"{name}: the pattern has {size} characters, and EventBridge allows {MAX_PATTERN}")

        # EventBridge does not complain about a wrong path. The message just has a gap.
        for field, path in messages[name]["paths"].items():
            if all(value(event, path) is None for event in raised):
                problems.append(f"{name}: no sample event has {path}, for <{field}>")
        if "--show" in sys.argv:
            print(f"\n{name}\n{message(messages[name], raised[0])}")

    if problems:
        sys.exit("\n" + "\n".join(problems))
    print(f"\n{len(events)} events, all as expected")


if __name__ == "__main__":
    main()
