# Which GitHub workflows can use your AWS roles?

GitHub Actions can sign in to AWS without stored keys. Then only the trust policy of a role decides who gets in, and many of them were copied from old tutorials. One missing slash is enough to let strangers in.

`github_roles.py` lists the roles that GitHub Actions can use, and says for each one who can use it, what is risky about that, and how to fix it. It only reads. It is one file and needs Python 3.9 or newer, nothing else.

## Use it

```bash
curl -fsSLO https://raw.githubusercontent.com/kpdagrt22/aws-zero-trust-landing-zone-tf/v0.1.0/tools/github-roles/github_roles.py
python3 github_roles.py
```

It asks AWS with your current sign-in, which needs the permission `iam:GetAccountAuthorizationDetails`. For [an account with five roles](tests/example.json), it says:

```text
deploy-2022
  May do:   everything (administrator)
  Used by:  every repository on GitHub
  DANGER:   Nothing checks the repository, so everybody with a GitHub account can use this role.
            Fix: Add the condition StringEquals "token.actions.githubusercontent.com:sub": "repo:<owner>/<repository>:ref:refs/heads/main"

deploy
  May do:   AmazonECS_FullAccess
  Used by:  every repository of every owner whose name starts with "acme"
  DANGER:   Anybody can create an account or an organization with such a name.
            Fix: End the name with a slash: repo:acme/<repository>:ref:refs/heads/main

tests
  May do:   AmazonS3FullAccess
  Used by:  every workflow of acme/shop: all branches, tags and pull requests
  RISK:     Everybody who can push a branch can use this role, before anybody has reviewed the change.
            Fix: Name the branch: repo:acme/shop:ref:refs/heads/main

release
  May do:   PowerUserAccess
  Used by:  acme/shop, only for refs/heads/main
  OK
```

**Without access to AWS,** ask somebody for the file and read that:

```bash
aws iam get-account-authorization-details --filter Role --output json > roles.json
python3 github_roles.py --file roles.json
```

**Before you create a role,** check its trust policy the same way: `--file trust.json`.

**In a script,** use `--json`, or the exit code: 1 if there is a danger or a risk, 2 if it could not read the roles.

## What the words mean

| Word | Meaning |
| --- | --- |
| `DANGER` | People outside of your organization can use the role |
| `RISK` | People inside can use it without a review, for example everybody who can push a branch |
| `NOTE` | Worth a look, but no reason to stop. Also used instead of `RISK` if the role has only `ReadOnlyAccess`, `ViewOnlyAccess` or `SecurityAudit`. These can still read a lot. |

Not every risk is a mistake. A role for `terraform plan` has to work in pull requests, so it shows up as a risk or a note, also the one from [`iam-oidc`](../../modules/iam-oidc/README.md). Make sure that such a role can only read.

## The mistakes it knows

| In the trust policy | Who gets in |
| --- | --- |
| No condition on `sub` | Every repository on GitHub |
| `repo:acme*` | Also `acme-evil/anything`, which anybody can create |
| `repo:*/shop:*` | Everybody who names a repository `shop` |
| Only `job_workflow_ref` | Every repository that calls this shared workflow |
| `StringNotLike` | Everybody who is not on the list |
| `repo:acme/*` | Every repository of `acme`, also a new one |
| `repo:acme/shop:*` or `:pull_request` | Code that nobody has reviewed |
| `environment:*` | A workflow can name a new environment, which has no protection |
| `...IfExists` or `ForAllValues:` | Tokens that do not have the claim at all |
| `StringEquals` with a `*` | Nobody. The star is a normal character there. |
| No condition on `aud` | Tokens that were made for another service |

It also understands the newer names with numbers (`repo:acme@123/shop@456:...`) and the other claims that AWS can check, such as `repository_id` and `ref`.

AWS refuses to create the worst of these policies today. But it [does not check roles that already exist](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_oidc_secure-by-default.html).

## What it does not see

- **GitHub.** Whether `main` is protected, or an environment needs an approval, is not in AWS. `OK` means that the trust policy names one branch or environment. Who can change that branch is up to GitHub.
- **What the role may do in detail.** It shows the names of the policies, and only knows `AdministratorAccess` and rules that allow everything.
- **Limits outside of the role,** such as service control policies.
- **GitHub Enterprise Server,** which has an address of its own.

It has not been used in a company's account yet. If a result is wrong, please [open an issue](https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/issues/new/choose) with the trust policy, without account numbers.

## Tests

```bash
python3 -m unittest discover tools/github-roles/tests
```
