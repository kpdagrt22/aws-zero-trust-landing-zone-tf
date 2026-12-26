#!/usr/bin/env python3
"""Lists the roles of an AWS account that GitHub Actions can use, says who can use
each one, what is risky about that, and how to fix it.

  github_roles.py                 ask AWS, with your current sign-in (it only reads)
  github_roles.py --file f.json   read a saved answer, or a single trust policy

To save the answer:
  aws iam get-account-authorization-details --filter Role --output json > f.json

It exits with 1 if it finds a danger or a risk, and with 2 if it cannot read the roles.
"""
import argparse
import json
import re
import subprocess
import sys
from urllib.parse import unquote

ISSUER = "token.actions.githubusercontent.com"
DANGER, RISK, NOTE = "DANGER", "RISK", "NOTE"
# Claims that name the repository, and claims that name what runs in it.
WHERE = ("repository", "repository_id", "repository_owner_id", "enterprise_id")
WHAT = ("ref", "environment", "workflow", "job_workflow_ref", "actor", "actor_id")
READ_ONLY = {"ReadOnlyAccess", "ViewOnlyAccess", "SecurityAudit"}


def as_list(value):
    return value if isinstance(value, list) else [] if value is None else [value]


def wild(text):
    return "*" in text or "?" in text


class Finding:
    """What is wrong. The gap says what is not checked: the owner, the repository, or
    what runs in it. Another condition can close it."""

    def __init__(self, level, problem, fix, gap=""):
        self.level, self.problem, self.fix, self.gap = level, problem, fix, gap


def any_repository(level=RISK, example="repo:<owner>/<repository>:ref:refs/heads/main"):
    return Finding(level, "Everybody who can push to one of these repositories can use this role, and also everybody "
                   "who can create a new one.", f"Use one role for each repository: {example}", "repository")


def claims(statement):
    """Returns what each claim must be, {claim: [patterns]}, and findings about
    conditions that do not do what they seem to."""
    must, findings = {}, []
    for full_operator, keys in (statement.get("Condition") or {}).items():
        qualifier, _, operator = full_operator.rpartition(":")
        if_exists = operator.endswith("IfExists")
        operator = operator.removesuffix("IfExists")
        for key, values in keys.items():
            host, _, claim = key.rpartition(":")
            if not host.lower().startswith(ISSUER):
                continue
            claim, values = claim.lower(), [str(value) for value in as_list(values)]
            if operator not in ("StringEquals", "StringEqualsIgnoreCase", "StringLike"):
                findings.append(Finding(NOTE, f"{full_operator} on {claim} only excludes some values. All others are allowed.",
                                        "Say what is allowed, with StringEquals or StringLike."))
                continue
            # Only sub and aud are in every token.
            if (if_exists or qualifier == "ForAllValues") and claim not in ("sub", "aud"):
                findings.append(Finding(NOTE, f"{full_operator} on {claim} is also true for a token without this claim.",
                                        f"Use {operator}."))
                continue
            if operator != "StringLike":
                dead = [value for value in values if wild(value)]
                if dead:
                    findings.append(Finding(NOTE, f'{full_operator} takes "*" as a normal character, so {dead[0]} never matches.',
                                            "Write the full value, or use StringLike."))
                # Marked, so that nobody takes the star for a wildcard.
                values = [value for value in values if not wild(value)]
            # Several conditions must all be true. Keep the narrower one.
            if claim not in must or sum(map(wild, values)) < sum(map(wild, must[claim])):
                must[claim] = values
    return must, findings


def split_subject(subject):
    """Splits a subject into owner, repository and the rest, or returns None if it
    does not start with a whole owner."""
    match = re.match(r"repo:([^/]+)/([^:]*)(?::(.*))?$", subject)
    return match.groups() if match and not wild(match[1]) else None


def check_subject(subject, read_only):
    """Returns who can use the role, and a finding or None."""
    if subject.startswith("job_workflow_ref:"):
        return check_workflow(subject.partition(":")[2])
    parts = split_subject(subject)
    if parts is None:
        if not subject.startswith("repo:") and not wild(subject):
            return f"tokens with the subject {subject}", None
        name = re.match(r"repo:([^/*?]+)[*?]", subject)
        if name:
            return (f'every repository of every owner whose name starts with "{name[1]}"',
                    Finding(DANGER, "Anybody can create an account or an organization with such a name.",
                            f"End the name with a slash: repo:{name[1]}/<repository>:ref:refs/heads/main", "owner"))
        return ("every repository on GitHub",
                Finding(DANGER, "Everybody with a GitHub account can use this role.",
                        "Name your repository: repo:<owner>/<repository>:ref:refs/heads/main", "owner"))
    owner, repository, what = parts
    main = f"repo:{owner}/{{}}:ref:refs/heads/main"
    if wild(repository):
        name = re.split(r"[*?]", repository)[0]
        return (f'every repository of {owner}' + (f' whose name starts with "{name}"' if name else ""),
                any_repository(example=main.format(name or "<repository>")))
    who = f"{owner}/{repository}"
    level = NOTE if read_only else RISK
    pushers = "Everybody who can push a branch can use this role, before anybody has reviewed the change."
    if what is None:
        return "nobody", Finding(NOTE, f"No token has the subject {subject}.", main.format(repository))
    if what == "*":
        return (f"every workflow of {who}: all branches, tags and pull requests",
                Finding(level, pushers, "Name the branch: " + main.format(repository), "what"))
    if what.startswith("pull_request"):
        return (f"pull requests in {who}",
                Finding(level, "The code of a pull request runs before anybody has reviewed it.",
                        "Give this role only read access, and use another one for changes from the main branch.", "what"))
    if what.startswith("ref:refs/heads/") and wild(what):
        return f"branches of {who} that match {what[15:]}", Finding(level, pushers, "Name the branch: " + main.format(repository), "what")
    if what.startswith("ref:") and wild(what):
        return (f"{who}, for {what[4:]}",
                Finding(NOTE, "Everybody who can push a tag can use this role.",
                        "Protect these tags with a ruleset in GitHub, or name an environment that needs an approval.",
                        "what"))
    if what.startswith("environment:") and wild(what):
        return (f"all environments of {who} that match {what[12:]}",
                Finding(level, "A workflow creates an environment by naming it. A new one has no protection.",
                        f"Name the environment: repo:{owner}/{repository}:environment:<name>", "what"))
    if wild(what):
        return f"{who}, for {what}", Finding(level, pushers, "Name the branch: " + main.format(repository), "what")
    return f"{who}, only for {what.removeprefix('ref:')}", None


def check_workflow(workflow):
    if wild(workflow.split("/")[0]) or "/" not in workflow:
        return ("every repository on GitHub",
                Finding(DANGER, "Everybody can name a workflow so that it matches.", "Name your repository in the subject.",
                        "owner"))
    return (f"every repository that calls {workflow}",
            Finding(DANGER, "If the repository of that workflow is public, everybody on GitHub can call it, with inputs "
                    "of their choice.",
                    f'Also check who calls it: "{ISSUER}:sub": "repo:<owner>/<repository>:*"', "owner"))


def close_gap(finding, exact):
    """Another condition can close the gap, or a part of it."""
    if finding is None:
        return None
    one_repository, one_owner = exact & {"repository", "repository_id"}, exact & {"repository_owner_id", "enterprise_id"}
    if finding.gap == "owner" and one_owner and not one_repository:
        return any_repository()
    if finding.gap in ("owner", "repository") and one_repository or finding.gap == "what" and exact & {"ref", "environment"}:
        return None
    return finding


def check_statement(statement, read_only):
    """Returns who can use the role because of this statement, and the findings."""
    must, findings = claims(statement)
    whos = []
    exact = {claim for claim, values in must.items() if values and not any(map(wild, values))}
    if any(not values for values in must.values()):
        return ["nobody"], findings
    subjects = must.get("sub")
    pinned = exact & set(WHERE)
    if subjects:
        for subject in subjects:
            who, finding = check_subject(subject, read_only)
            limits = [f"{claim} {' or '.join(must[claim])}" for claim in (*WHERE, *WHAT) if claim in must]
            finding = close_gap(finding, exact)
            whos.append(who + (", but only for " + " and ".join(limits) if limits else ""))
            if finding:
                findings.append(finding)
    elif pinned:
        named = " and ".join(f"{claim} {' or '.join(must[claim])}" for claim in sorted(pinned))
        whos.append(f"repositories with {named}")
        if not exact & {"repository", "repository_id"}:
            findings.append(any_repository())
        elif not exact & {"ref", "environment"}:
            findings.append(Finding(NOTE if read_only else RISK, "All branches and pull requests of this repository can use this role.",
                                    f'Name the branch too: "{ISSUER}:ref": "refs/heads/main"'))
    elif "job_workflow_ref" in must:
        for workflow in must["job_workflow_ref"]:
            who, finding = check_workflow(workflow)
            whos.append(who)
            findings.append(finding)
    else:
        whos.append("every repository on GitHub")
        findings.append(Finding(DANGER, "Nothing checks the repository, so everybody with a GitHub account can use this role.",
                                f'Add the condition StringEquals "{ISSUER}:sub": "repo:<owner>/<repository>:ref:refs/heads/main"'))
    if "aud" not in must or any(map(wild, must["aud"])):
        findings.append(Finding(NOTE, "The audience is not checked, so a token that was made for another service may work here.",
                                f'Add the condition StringEquals "{ISSUER}:aud": "sts.amazonaws.com"'))
    return whos, findings


def is_github(statement):
    if statement.get("Effect") != "Allow" or not isinstance(statement.get("Principal"), dict):
        return False
    return any(f"oidc-provider/{ISSUER}" in provider for provider in as_list(statement["Principal"].get("Federated")))


def permissions(role):
    """Returns the names of the policies, whether they only read, and whether they
    allow everything. Unknown policies count as more than reading."""
    attached = [policy["PolicyName"] for policy in role.get("AttachedManagedPolicies", [])]
    inline = role.get("RolePolicyList", [])
    everything = "AdministratorAccess" in attached or any(
        statement.get("Effect") == "Allow" and "*" in as_list(statement.get("Action")) and "*" in as_list(statement.get("Resource"))
        for policy in inline for statement in as_list(document(policy.get("PolicyDocument")).get("Statement")))
    names = attached + [policy["PolicyName"] for policy in inline]
    return names, bool(names) and set(names) <= READ_ONLY, everything


def document(value):
    """The AWS command line tool gives a policy as an object, the API as text."""
    return json.loads(unquote(value)) if isinstance(value, str) else value or {}


def roles_in(data):
    if "Statement" in data:
        return [{"RoleName": "(trust policy)", "AssumeRolePolicyDocument": data}]
    for key in ("RoleDetailList", "Roles"):
        if key in data:
            return data[key]
    if "Role" in data:
        return [data["Role"]]
    raise ValueError("this is neither a list of roles nor a trust policy")


def check(data):
    """Returns the roles that GitHub can use, the worst first."""
    results = []
    for role in roles_in(data):
        statements = [s for s in as_list(document(role.get("AssumeRolePolicyDocument")).get("Statement")) if is_github(s)]
        if not statements:
            continue
        names, read_only, everything = permissions(role)
        who, findings = [], []
        for statement in statements:
            more_who, more_findings = check_statement(statement, read_only)
            who += more_who
            findings += more_findings
        order = [DANGER, RISK, NOTE]
        unique = {(f.level, f.problem, f.fix): f for f in findings}
        findings = sorted(unique.values(), key=lambda f: order.index(f.level))
        results.append({"role": role["RoleName"], "policies": names, "everything": everything, "who": list(dict.fromkeys(who)),
                        "findings": [{"level": f.level, "problem": f.problem, "fix": f.fix} for f in findings]})
    rank = {DANGER: 0, RISK: 1, NOTE: 2}
    return sorted(results, key=lambda r: (min([rank[f["level"]] for f in r["findings"]], default=3), not r["everything"], r["role"]))


def ask_aws():
    command = ["aws", "iam", "get-account-authorization-details", "--filter", "Role", "--output", "json"]
    try:
        result = subprocess.run(command, capture_output=True, text=True)
    except FileNotFoundError:
        raise ValueError("the AWS command line tool is not installed; use --file") from None
    if result.returncode != 0:
        raise ValueError(result.stderr.strip())
    return json.loads(result.stdout)


def show(results):
    for result in results:
        may = "everything (administrator)" if result["everything"] else ", ".join(result["policies"]) or "unknown"
        print(f"{result['role']}\n  May do:   {may}")
        for who in result["who"]:
            print(f"  Used by:  {who}")
        for finding in result["findings"]:
            print(f"  {finding['level'] + ':':<9} {finding['problem']}\n            Fix: {finding['fix']}")
        if not result["findings"]:
            print("  OK")
        print()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--file", help="a saved answer of AWS, or a trust policy; - for standard input")
    parser.add_argument("--json", action="store_true", help="print the result as JSON")
    arguments = parser.parse_args()
    try:
        if arguments.file == "-":
            data = json.load(sys.stdin)
        elif arguments.file:
            with open(arguments.file, encoding="utf-8-sig") as file:
                data = json.load(file)
        else:
            data = ask_aws()
        results = check(data)
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    levels = [finding["level"] for result in results for finding in result["findings"]]
    if arguments.json:
        print(json.dumps(results, indent=2))
    else:
        show(results)
        count = lambda level: sum(any(f["level"] == level for f in r["findings"]) for r in results)
        print(f"GitHub Actions can use {len(results)} roles. In danger: {count(DANGER)}. With a risk: {count(RISK)}.")
    return 1 if DANGER in levels or RISK in levels else 0


if __name__ == "__main__":
    sys.exit(main())
