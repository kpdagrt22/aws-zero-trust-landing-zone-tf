"""Tries the Terraform examples in all READMEs and in modules/*/examples, like
somebody who copies them.

Each example goes into an empty folder outside of this repository, and Terraform
loads the modules from Git. Then it makes a plan with a simulated AWS, so this
needs no account. Only the address of the repository is replaced, by a copy of the
files here.

    python3 tools/readme-examples/check.py [part of a path]
"""

import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = re.compile(r'"github\.com/kpdagrt22/aws-zero-trust-landing-zone-tf//([^"?]+)\?ref=[^"]+"')

# Values that AWS would send, where any text would not do.
TEST = """
mock_provider "aws" {
  mock_data "aws_partition" { defaults = { partition = "aws" } }
  mock_data "aws_region" { defaults = { region = "eu-central-1" } }
  mock_data "aws_caller_identity" { defaults = { account_id = "111122223333" } }
  mock_data "aws_availability_zones" { defaults = { names = ["eu-central-1a", "eu-central-1b"] } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{\\"Statement\\":[]}", minified_json = "{\\"Statement\\":[]}" } }
}

run "example" {
  command = plan
}
"""

# Terraform finds the provider without this, but "terraform test" does not use the
# simulated one if only modules need it.
PROVIDER = """
terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}
"""

VARIABLES = """
variables {
  eks_cluster_name = "prod"
  auditor_arns     = ["arn:aws:iam::111122223333:role/auditor"]
}
"""


def run(*command, cwd):
    result = subprocess.run([*map(str, command)], cwd=cwd, text=True, encoding="utf-8", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return result.returncode, result.stdout


def examples():
    """Yields a name and the Terraform code of each example."""
    for readme in [ROOT / "README.md", *sorted(ROOT.glob("modules/*/README.md"))]:
        code = [c for c in re.findall(r"^```hcl\n(.*?)^```", readme.read_text(encoding="utf-8"), re.S | re.M) if SOURCE.search(c)]
        if not code:
            sys.exit(f"{readme.relative_to(ROOT)} has no example")
        for number, block in enumerate(code, 1):
            yield f"{readme.relative_to(ROOT).as_posix()}#{number}", block
    for file in sorted(ROOT.glob("modules/*/examples/*/main.tf")):
        module = file.parents[2].relative_to(ROOT).as_posix()
        code = file.read_text(encoding="utf-8").replace('"../.."', f'"github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//{module}?ref=main"')
        yield file.relative_to(ROOT).as_posix(), code


def main():
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    failed = 0
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
        temp = pathlib.Path(temp)
        origin = temp / "origin"
        _, files = run("git", "-c", f"safe.directory={ROOT.as_posix()}", "ls-files", "-co", "--exclude-standard", "modules", cwd=ROOT)
        for name in files.splitlines():
            if (ROOT / name).exists():
                (origin / name).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(ROOT / name, origin / name)
        for command in (["init", "-q"], ["add", "."], ["-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "-qm", "test"]):
            code, out = run("git", *command, cwd=origin)
            if code:
                sys.exit(out)
        address = f"git::{origin.as_uri()}"

        for number, (name, code) in enumerate(examples()):
            if only not in name:
                continue
            folder = temp / f"example{number}"
            folder.mkdir()
            (folder / "main.tf").write_text(SOURCE.sub(rf'"{address}//\1"', code), encoding="utf-8")
            if "required_providers" not in code:
                (folder / "provider.tf").write_text(PROVIDER, encoding="utf-8")
            status, out = run("terraform", "init", "-input=false", "-no-color", cwd=folder)
            if status == 0:
                (folder / "main.tftest.hcl").write_text(TEST + (VARIABLES if 'variable "' in code else ""), encoding="utf-8")
                status, out = run("terraform", "test", "-no-color", "-verbose", cwd=folder)
                # Names of this project would be a surprise in somebody else's account.
                names = [n for n in re.findall(r'"([^"]*aws-zero-trust[^"]*)"', out) if "github.com/" not in n]
                if status == 0 and "name_prefix" in code and names:
                    status, out = 1, f"Names of this project: {sorted(set(names))}"
            print(f"{'FAILED' if status else 'ok':7}{name}", flush=True)
            if status:
                failed += 1
                print(out, flush=True)
    return failed


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
