"""Run with: python3 -m unittest discover tools/github-roles/tests"""
import io
import json
import subprocess
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import github_roles as tool  # noqa: E402

PROVIDER = f"arn:aws:iam::111122223333:oidc-provider/{tool.ISSUER}"
AUD = {"aud": "sts.amazonaws.com"}


def trust(equals=None, like=None, provider=PROVIDER, **others):
    """A trust policy. The conditions are given without the name of the issuer."""
    condition = {"StringEquals": {**AUD, **(equals or {})}, "StringLike": like or {}, **others}
    return {"Version": "2012-10-17", "Statement": [{
        "Effect": "Allow", "Principal": {"Federated": provider}, "Action": "sts:AssumeRoleWithWebIdentity",
        "Condition": {op: {f"{tool.ISSUER}:{claim}": value for claim, value in keys.items()}
                      for op, keys in condition.items() if keys}}]}


def check(policy, policies=("deploy",)):
    return tool.check({"RoleDetailList": [{"RoleName": "role", "AssumeRolePolicyDocument": policy,
                                           "AttachedManagedPolicies": [{"PolicyName": name} for name in policies]}]})[0]


def levels(policy, **options):
    return [finding["level"] for finding in check(policy, **options)["findings"]]


class Subjects(unittest.TestCase):
    """The subject decides nearly everything."""
    CASES = [
        # subject, level, a part of who can use it
        ("repo:acme/shop:ref:refs/heads/main", None, "acme/shop, only for refs/heads/main"),
        ("repo:acme/shop:environment:production", None, "environment:production"),
        ("repo:acme@123/shop@456:ref:refs/heads/main", None, "acme@123/shop@456, only for refs/heads/main"),
        ("*", tool.DANGER, "every repository on GitHub"),
        ("repo:*", tool.DANGER, "every repository on GitHub"),
        ("repo:*/shop:ref:refs/heads/main", tool.DANGER, "every repository on GitHub"),
        ("repo:*acme/shop:*", tool.DANGER, "every repository on GitHub"),
        ("repo:acme*", tool.DANGER, 'whose name starts with "acme"'),
        ("repo:acme-*/shop:ref:refs/heads/main", tool.DANGER, 'whose name starts with "acme-"'),
        ("repo:acm?/shop:*", tool.DANGER, 'whose name starts with "acm"'),
        ("repo:acme/*", tool.RISK, "every repository of acme"),
        ("repo:acme/*:ref:refs/heads/main", tool.RISK, "every repository of acme"),
        ("repo:acme/shop*", tool.RISK, 'every repository of acme whose name starts with "shop"'),
        ("repo:acme/shop:*", tool.RISK, "all branches, tags and pull requests"),
        ("repo:acme/shop:pull_request", tool.RISK, "pull requests in acme/shop"),
        ("repo:acme/shop:ref:refs/heads/*", tool.RISK, "branches of acme/shop"),
        ("repo:acme/shop:ref:refs/heads/main*", tool.RISK, "match main*"),
        ("repo:acme/shop:environment:*", tool.RISK, "all environments"),
        ("repo:acme/shop:ref:refs/tags/v*", tool.NOTE, "refs/tags/v*"),
        ("repo:acme/shop", tool.NOTE, "nobody"),
        ("job_workflow_ref:acme/build/.github/workflows/deploy.yml@refs/heads/main", tool.DANGER, "that calls acme/build"),
    ]

    def test_subjects(self):
        for subject, level, who in self.CASES:
            with self.subTest(subject):
                result = check(trust(like={"sub": subject}))
                self.assertEqual([f["level"] for f in result["findings"]], [level] if level else [])
                self.assertIn(who, " ".join(result["who"]))
                self.assertTrue(all(f["fix"] for f in result["findings"]))

    def test_the_worst_subject_counts(self):
        policy = trust(like={"sub": ["repo:acme/shop:ref:refs/heads/main", "repo:acme*"]})
        self.assertEqual(levels(policy), [tool.DANGER])
        self.assertEqual(len(check(policy)["who"]), 2)


class Conditions(unittest.TestCase):
    SUB = "repo:acme/shop:ref:refs/heads/main"

    def test_no_check_of_the_repository(self):
        self.assertEqual(levels(trust()), [tool.DANGER])

    def test_no_condition_at_all(self):
        policy = trust()
        del policy["Statement"][0]["Condition"]
        self.assertEqual(levels(policy), [tool.DANGER, tool.NOTE])

    def test_missing_audience(self):
        policy = trust({"sub": self.SUB})
        del policy["Statement"][0]["Condition"]["StringEquals"][f"{tool.ISSUER}:aud"]
        self.assertEqual(levels(policy), [tool.NOTE])
        self.assertIn("audience", check(policy)["findings"][0]["problem"])

    def test_star_with_string_equals_matches_nothing(self):
        result = check(trust({"sub": "repo:acme/shop:*"}))
        self.assertEqual(result["who"], ["nobody"])
        self.assertEqual([f["level"] for f in result["findings"]], [tool.NOTE])

    def test_excluding_is_not_enough(self):
        policy = trust(StringNotLike={"sub": "repo:evil/*"})
        self.assertEqual(levels(policy), [tool.DANGER, tool.NOTE])

    def test_conditions_that_a_missing_claim_passes(self):
        for operator in ("ForAllValues:StringEquals", "StringEqualsIfExists"):
            with self.subTest(operator):
                policy = trust(**{operator: {"repository_id": "456"}})
                self.assertEqual(levels(policy), [tool.DANGER, tool.NOTE])

    def test_only_the_shared_workflow(self):
        policy = trust({"job_workflow_ref": "acme/build/.github/workflows/deploy.yml@refs/heads/main"})
        self.assertEqual(levels(policy), [tool.DANGER])

    def test_other_claims_close_a_gap(self):
        cases = [
            ({"repository_id": "456"}, {"sub": "repo:acme*"}, []),
            ({"repository_owner_id": "123"}, {"sub": "repo:acme*"}, [tool.RISK]),
            ({"ref": "refs/heads/main"}, {"sub": "repo:acme/shop:*"}, []),
            ({"ref": "refs/heads/main"}, {"sub": "repo:acme/*"}, [tool.RISK]),
            ({"ref": "refs/heads/main"}, {"sub": "repo:acme*"}, [tool.DANGER]),
            ({"repository_id": "456"}, {}, [tool.RISK]),
            ({"repository_id": "456", "ref": "refs/heads/main"}, {}, []),
            ({"repository_owner_id": "123", "ref": "refs/heads/main"}, {}, [tool.RISK]),
        ]
        for equals, like, expected in cases:
            with self.subTest(equals=equals, like=like):
                self.assertEqual(levels(trust(equals, like)), expected)


class Roles(unittest.TestCase):
    ANY_BRANCH = trust(like={"sub": "repo:acme/shop:*"})

    def test_a_role_that_only_reads_is_less_of_a_risk(self):
        self.assertEqual(levels(self.ANY_BRANCH, policies=["ReadOnlyAccess"]), [tool.NOTE])
        self.assertEqual(levels(self.ANY_BRANCH, policies=["ReadOnlyAccess", "deploy"]), [tool.RISK])
        self.assertEqual(levels(self.ANY_BRANCH, policies=[]), [tool.RISK])  # list-roles does not say what it may do

    def test_but_not_if_strangers_can_use_it(self):
        self.assertEqual(levels(trust(), policies=["ReadOnlyAccess"]), [tool.DANGER])

    def test_administrators(self):
        everything = {"PolicyName": "all", "PolicyDocument": {"Statement": {"Effect": "Allow", "Action": "*", "Resource": "*"}}}
        role = {"RoleName": "r", "AssumeRolePolicyDocument": self.ANY_BRANCH, "RolePolicyList": [everything]}
        self.assertTrue(tool.check({"RoleDetailList": [role]})[0]["everything"])
        self.assertTrue(check(self.ANY_BRANCH, policies=["AdministratorAccess"])["everything"])
        self.assertFalse(check(self.ANY_BRANCH)["everything"])

    def test_other_roles_are_left_out(self):
        others = [{"RoleName": "ec2", "AssumeRolePolicyDocument": {"Statement": [
                      {"Effect": "Allow", "Principal": {"Service": "ec2.amazonaws.com"}, "Action": "sts:AssumeRole"}]}},
                  {"RoleName": "gitlab", "AssumeRolePolicyDocument": trust(
                      provider="arn:aws:iam::111122223333:oidc-provider/gitlab.com")}]
        self.assertEqual(tool.check({"Roles": others}), [])

    def test_a_policy_as_encoded_text(self):
        encoded = json.dumps(self.ANY_BRANCH).replace("{", "%7B").replace("}", "%7D").replace('"', "%22")
        self.assertEqual(levels(encoded), [tool.RISK])

    def test_the_worst_role_comes_first(self):
        roles = [{"RoleName": name, "AssumeRolePolicyDocument": policy} for name, policy in (
            ("a-good", trust({"sub": "repo:acme/shop:ref:refs/heads/main"})), ("b-risk", self.ANY_BRANCH), ("c-danger", trust()))]
        self.assertEqual([r["role"] for r in tool.check({"Roles": roles})], ["c-danger", "b-risk", "a-good"])


class Command(unittest.TestCase):
    def run_tool(self, *arguments, stdin=""):
        return subprocess.run([sys.executable, str(HERE.parent / "github_roles.py"), *arguments],
                              input=stdin, capture_output=True, text=True)

    def test_exit_codes(self):
        good, bad = trust({"sub": "repo:acme/shop:ref:refs/heads/main"}), trust()
        self.assertEqual(self.run_tool("--file", "-", stdin=json.dumps(good)).returncode, 0)
        self.assertEqual(self.run_tool("--file", "-", stdin=json.dumps(bad)).returncode, 1)
        for wrong in ("", "{}", "[]", '{"Statement": 1}', "null"):
            with self.subTest(wrong):
                result = self.run_tool("--file", "-", stdin=wrong)
                self.assertEqual((result.returncode, result.stdout), (2, ""), result)
                self.assertTrue(result.stderr.startswith("error: "))

    def test_the_example_in_the_guide(self):
        """The guide shows the output for example.json."""
        with open(HERE / "example.json", encoding="utf-8") as file:
            results = tool.check(json.load(file))
        output = io.StringIO()
        with redirect_stdout(output):
            tool.show(results)
        self.assertIn(output.getvalue().strip(), (HERE.parent / "README.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
