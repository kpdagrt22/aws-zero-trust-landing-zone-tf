# Account alerts

An email when somebody changes something dangerous in your AWS account. CloudTrail records such changes, but tells nobody about them.

| Alert | It arrives when |
| --- | --- |
| [`root-used`](#root-used) | Somebody signs in as the root user, tries to, or changes something with it |
| [`records-changed`](#records-changed) | CloudTrail, AWS Config, GuardDuty, Security Hub or the flow logs of a network are stopped or changed |
| [`access-changed`](#access-changed) | Users, roles, their rights or their trust are changed, or a second factor is removed |
| [`key-changed`](#key-changed) | An encryption key is disabled or deleted, or its policy is changed |
| [`bucket-opened`](#bucket-opened) | A bucket gets another policy or loses its protection against public access |
| [`threat-found`](#threat-found) | GuardDuty finds something with a severity of 7 or more |
| [`alerts-changed`](#alerts-changed) | Somebody changes these alerts |

You also get an alert if such a change was tried and refused. For an attacker, that is often the first step.

## Use it

```hcl
module "alerts" {
  source = "github.com/kpdagrt22/aws-zero-trust-landing-zone-tf//modules/account-alerts?ref=main" # it will be in v0.2.0

  email_addresses = ["security@example.com"]

  # Changes to access, keys and buckets by these roles are expected.
  expected_role_arns = ["arn:aws:iam::111122223333:role/deploy"]
}
```

**It needs a trail of CloudTrail** that records management events in all regions. Without one, AWS does not tell the rules about any change, and you get no error either. [`security-baseline`](../security-baseline/README.md) creates such a trail.

**Keep the three regions in `other_regions`,** and add all that you use. AWS reports all changes to users and roles in `us-east-1`, wherever you are, and sign-ins of the root user in one of the three.

**Choose the expected roles with care.** If somebody steals one of them, you will not hear about new access that they give themselves.

### 1. Confirm each address

AWS sends each address an email with a link. Until somebody opens it, no alerts arrive.

Every alert then has a link at its end to stop the emails, and anybody who gets the alert can use it. To prevent that, don't open the link in the first email. Copy its address, and take the part after `Token=`:

```bash
aws sns confirm-subscription --topic-arn "<topic_arn>" --token "<token>" --authenticate-on-unsubscribe true
```

### 2. Test it

These two commands change nothing that matters, but each one has to send you an `alerts-changed`. The second one takes the way through another region:

```bash
aws sns set-topic-attributes --topic-arn "<topic_arn>" --attribute-name DisplayName --attribute-value "AWS account alerts"
aws iam tag-role --role-name account-alerts --tags Key=tested,Value=yes
```

If nothing arrives after 15 minutes, look at the [limits](#limits).

## What an alert says

```text
Somebody changed what is recorded about the account.
What: StopLogging (cloudtrail.amazonaws.com)
Changed: main-trail
Who: arn:aws:iam::111122223333:user/alice
From: 192.0.2.10
When: 2026-12-27T09:00:00Z
Where: account 111122223333, region ap-south-1
Error, if it did not work:
What to do: https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/main/modules/account-alerts/README.md#records-changed
The whole record: aws cloudtrail lookup-events --region ap-south-1 --lookup-attributes AttributeKey=EventId,AttributeValue=2f1b6a5e-...
```

## What to do

For every alert, first ask the person behind "Who", but not by email or chat: an attacker may read those too. If nobody knows about the change, act as if the account was broken into. AWS has [a list of steps](https://repost.aws/knowledge-center/potential-account-compromise).

To see what else the same person did, for example the user `alice` or the session name at the end of a role:

```bash
aws cloudtrail lookup-events --region <region> --lookup-attributes AttributeKey=Username,AttributeValue=alice
```

### root-used

Only [a few tasks](https://docs.aws.amazon.com/IAM/latest/UserGuide/root-user-tasks.html) need the root user, so this should almost never happen.

1. **"Sign-in: Failure"** means that somebody knows the email address of the root user, but not the password or the second factor. Check that both are strong.
2. **If somebody got in,** change the password, and remove access keys and second factors that you don't know. Then look for new users and roles.

### records-changed

Attackers often switch off the records first. While the trail is off, no other alert arrives either.

1. **Switch it on again:** `aws cloudtrail start-logging --name <trail>`, `aws configservice start-configuration-recorder --configuration-recorder-name <name>`, or apply your Terraform.
2. **Look at the time in between.** The trail has a gap there, but AWS keeps all changes of the last 90 days in another place too: `aws cloudtrail lookup-events --region <region> --start-time <time>`.

### access-changed

1. **Look at the whole record.** Did a role start to trust another account, or did somebody get more rights than they need?
2. **Undo it,** and disable new access keys: `aws iam update-access-key --user-name <user> --access-key-id <key> --status Inactive`.
3. **If it was you,** and you change access with a role as part of your job, add this role to `expected_role_arns`.

### key-changed

Data that is encrypted with a deleted key is lost for good. But AWS waits for at least seven days.

1. **Keep the key:** `aws kms cancel-key-deletion --key-id <key>`, then `aws kms enable-key --key-id <key>`.
2. **If its policy was changed,** check who may use it now: `aws kms get-key-policy --key-id <key>`.

### bucket-opened

1. **Close it first,** if it should not be public:

   ```bash
   aws s3api put-public-access-block --bucket <bucket> --public-access-block-configuration \
     BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
   ```

2. **Check the policy for other accounts:** `aws s3api get-bucket-policy --bucket <bucket>`. The setting above does not stop those.

### threat-found

The alert has a command that shows the whole finding. AWS describes [each type](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_finding-types-active.html), and what to do about it.

### alerts-changed

Every change with Terraform sends this alert too. If it was not you, apply your Terraform again, and check that all rules are on: `aws events list-rules --name-prefix account-alerts`.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| email_addresses | Who gets the alerts. Each address first gets an email from AWS with a link to confirm. | `set(string)` | n/a | yes |
| expected_role_arns | Roles that change access, keys and buckets as their job, for example the one that runs Terraform. Such changes by them send no alert, everything else still does. | `set(string)` | `[]` | no |
| kms_key_arn | Your own KMS key to encrypt the messages while SNS stores them. Its key policy must let IAM policies of the account decide, as the one of the module kms does. If somebody disables this key, no alerts arrive, not even about that. Null stores them without a key. | `string` | `null` | no |
| name | Name of the topic and the role, and the start of the names of all rules. | `string` | `"account-alerts"` | no |
| other_regions | Regions to watch besides the one of the provider. AWS reports all changes to IAM in us-east-1, and sign-ins of the root user in one of these three. | `set(string)` | ```[ "us-east-1", "us-east-2", "us-west-2" ]``` | no |
| tags | Tags for all resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| rule_names | Names of the rules. They are the same in every region that is watched. |
| topic_arn | The SNS topic that all alerts go to. Subscribe more to it, for example a phone number or a queue. |
<!-- END_TF_DOCS -->

## Limits

- **Somebody with enough rights can switch the alerts off.** If they start with the topic or with the rule `alerts-changed`, nobody hears about it. The CI roles of [`iam-oidc`](../iam-oidc/README.md) cannot do that.
- **Only the regions in the list are watched.** An attacker may start servers in one that you never use, but changes to access always show up.
- **It knows a list of actions.** AWS adds new ones, and some risky ones are left out because they happen every day, for example starting a server with a powerful role.
- **AWS promises no time.** Most alerts should take a few minutes.
- **Only reading is not reported,** for example if somebody downloads your data.
- **Security Hub does not count these alerts.** Its checks `CloudWatch.1` to `CloudWatch.14` look for another way to build them, with metric filters, and stay red.

## What it costs

Nothing for most accounts. The first 1,000 emails of a month are free, and 1,000 more cost $0.02. AWS does not charge for its own events, and $1 for a million that another region passes on.

## Tests

```bash
cd modules/account-alerts
terraform init -backend=false
terraform test                # the rules, the regions and the role
python3 tests/events/test.py  # needs Java 17 and Maven
```

The second one sends [60 sample events](tests/events/samples.py) through the rules, with [the matcher](https://github.com/aws/event-ruler) that AWS uses itself: 44 that need an alert and 16 that don't. With `--show`, it prints the messages. Both need no AWS account.

It has never been created in AWS.
