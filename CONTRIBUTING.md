# Contributing

Bug reports, questions and pull requests are welcome. For anything larger than a small fix, open an issue first, so that we agree on the approach before you write code.

Report security problems privately, as described in [SECURITY.md](SECURITY.md), never in a public issue.

## Test your change

You need [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or newer, but no AWS account:

```bash
make validate    # format and syntax of all parts
make test        # who can use the roles, what they can do, and whether the examples work
make lint        # needs TFLint
checkov -d .     # needs Checkov
```

CI runs all of this for each pull request, and never signs in to AWS. If you tried your change in a real account, say so in the pull request. That helps a lot, because CI cannot do it.

## Before you open a pull request

- Keep it to one change, and add a test that fails without it. The [tests of `iam-oidc`](modules/iam-oidc/tests) show how to do that without an AWS account.
- If you change inputs or outputs of a module, run `make docs`. It needs [terraform-docs](https://github.com/terraform-docs/terraform-docs) 0.25.1 and updates the tables in the READMEs.
- If a change costs money in AWS, say how much.
- Never commit account numbers, keys, state files or `terraform.tfvars`.
