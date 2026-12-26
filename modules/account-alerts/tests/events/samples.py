"""Sample events, as CloudTrail records them, and which alert each one has to raise.

The shape of the records is from the CloudTrail documentation. Names and numbers are
made up. EXPECTED_ROLE is the role that the test gives to expected_role_arns.
"""

ACCOUNT = "111122223333"
EXPECTED_ROLE = f"arn:aws:iam::{ACCOUNT}:role/deploy"

ROOT = {"type": "Root", "principalId": ACCOUNT, "arn": f"arn:aws:iam::{ACCOUNT}:root", "accountId": ACCOUNT}
ALICE = {"type": "IAMUser", "principalId": "AIDAEXAMPLEALICE", "arn": f"arn:aws:iam::{ACCOUNT}:user/alice",
         "accountId": ACCOUNT, "accessKeyId": "AKIAEXAMPLEALICE", "userName": "alice"}
# A user with a second factor has a session, but no role behind it.
ALICE_MFA = {**ALICE, "sessionContext": {"attributes": {"creationDate": "2026-12-27T08:00:00Z", "mfaAuthenticated": "true"}}}


def role(name, session):
    return {
        "type": "AssumedRole",
        "principalId": f"AROAEXAMPLE:{session}",
        "arn": f"arn:aws:sts::{ACCOUNT}:assumed-role/{name}/{session}",
        "accountId": ACCOUNT,
        "sessionContext": {
            "sessionIssuer": {"type": "Role", "principalId": "AROAEXAMPLE", "arn": f"arn:aws:iam::{ACCOUNT}:role/{name}",
                              "accountId": ACCOUNT, "userName": name},
            "attributes": {"creationDate": "2026-12-27T08:00:00Z", "mfaAuthenticated": "false"},
        },
    }


BOB = role("developer", "bob")
DEPLOY = role("deploy", "github")
AWS = {"type": "AWSService", "invokedBy": "cloudtrail.amazonaws.com"}


def public_access(**settings):
    """What the S3 API records about its protection against public access."""
    return {"publicAccessBlock": "", "bucketName": "invoices", "Host": "invoices.s3.ap-south-1.amazonaws.com",
            "PublicAccessBlockConfiguration": {"xmlns": "http://s3.amazonaws.com/doc/2006-03-01/", **settings}}


ALL_ON = {"BlockPublicAcls": True, "IgnorePublicAcls": True, "BlockPublicPolicy": True, "RestrictPublicBuckets": True}
BUCKET = {"bucketName": "invoices", "Host": "invoices.s3.ap-south-1.amazonaws.com"}
REFUSED = {"errorCode": "AccessDenied", "errorMessage": "User is not authorized"}

ROOT_USED, RECORDS, ACCESS, KEY, BUCKET_OPENED, THREAT, ALERTS = (
    "root-used", "records-changed", "access-changed", "key-changed", "bucket-opened", "threat-found", "alerts-changed")


def rule(name):
    return {"name": name}


# what happens, who does it, the service, the action, its parameters, the alerts it raises
CLOUDTRAIL = [
    ("the root user signs in", ROOT, "signin", "ConsoleLogin", None, [ROOT_USED],
     {"eventType": "AwsConsoleSignIn", "awsRegion": "us-east-2", "responseElements": {"ConsoleLogin": "Success"}}),
    ("somebody tries to sign in as the root user", ROOT, "signin", "ConsoleLogin", None, [ROOT_USED],
     {"eventType": "AwsConsoleSignIn", "awsRegion": "us-west-2", "errorMessage": "Failed authentication",
      "responseElements": {"ConsoleLogin": "Failure"}}),
    ("the root user creates an access key for itself", ROOT, "iam", "CreateAccessKey", None, [ROOT_USED, ACCESS]),
    ("the root user starts a server", ROOT, "ec2", "RunInstances", {"instanceType": "t4g.nano"}, [ROOT_USED]),
    ("the root user tries something that the organization forbids", ROOT, "ec2", "RunInstances", None, [ROOT_USED], REFUSED),
    ("AWS does something in the name of the root user", {**ROOT, "invokedBy": "support.amazonaws.com"}, "support",
     "DescribeTrustedAdvisorChecks", None, []),
    ("AWS renews a key", AWS, "kms", "RotateKey", None, [], {"eventType": "AwsServiceEvent"}),
    ("a user signs in", ALICE, "signin", "ConsoleLogin", None, [],
     {"eventType": "AwsConsoleSignIn", "awsRegion": "us-east-1", "responseElements": {"ConsoleLogin": "Success"}}),

    ("a user stops CloudTrail", ALICE, "cloudtrail", "StopLogging", rule("main-trail"), [RECORDS]),
    ("the deploy role stops CloudTrail", DEPLOY, "cloudtrail", "StopLogging", rule("main-trail"), [RECORDS]),
    ("a developer tries to delete the trail", BOB, "cloudtrail", "DeleteTrail", None, [RECORDS], REFUSED),
    ("a trail records less", ALICE, "cloudtrail", "PutEventSelectors", {"trailName": "main-trail"}, [RECORDS]),
    ("AWS Config stops", ALICE, "config", "StopConfigurationRecorder", {"configurationRecorderName": "default"}, [RECORDS]),
    ("GuardDuty is switched off", ALICE, "guardduty", "UpdateDetector", {"detectorId": "12abc34d", "enable": False}, [RECORDS]),
    ("a filter hides findings of GuardDuty", ALICE, "guardduty", "CreateFilter",
     {"detectorId": "12abc34d", "name": "quiet", "action": "ARCHIVE"}, [RECORDS]),
    ("Security Hub is switched off", ALICE, "securityhub", "DisableSecurityHubV2", None, [RECORDS]),
    ("the log of a network is deleted", ALICE, "ec2", "DeleteFlowLogs", {"DeleteFlowLogsRequest": {"FlowLogId": "fl-1"}}, [RECORDS]),
    ("a trail gets a tag", ALICE, "cloudtrail", "AddTags", {"resourceId": "main-trail"}, []),
    ("a server starts", BOB, "ec2", "RunInstances", {"instanceType": "t4g.nano"}, []),

    ("a user makes a role trust somebody else", ALICE, "iam", "UpdateAssumeRolePolicy", {"roleName": "admin"}, [ACCESS]),
    ("the same, with a second factor", ALICE_MFA, "iam", "UpdateAssumeRolePolicy", {"roleName": "admin"}, [ACCESS]),
    ("a developer gives a role all rights", BOB, "iam", "AttachRolePolicy",
     {"roleName": "developer", "policyArn": "arn:aws:iam::aws:policy/AdministratorAccess"}, [ACCESS]),
    ("a developer tries to, and may not", BOB, "iam", "AttachRolePolicy", None, [ACCESS], REFUSED),
    ("a user joins the administrators", ALICE, "iam", "AddUserToGroup", {"userName": "alice", "groupName": "admins"}, [ACCESS]),
    ("a second factor is removed", ALICE, "iam", "DeactivateMFADevice", {"userName": "carol"}, [ACCESS]),
    ("other workflows may sign in", ALICE, "iam", "CreateOpenIDConnectProvider",
     {"url": "https://token.actions.example.com"}, [ACCESS]),
    ("the deploy role changes a role", DEPLOY, "iam", "PutRolePolicy", {"roleName": "app", "policyName": "read"}, []),
    ("a role gets a tag", ALICE, "iam", "TagRole", {"roleName": "app"}, []),
    ("a role with a similar name changes a role", role("deploy-2", "x"), "iam", "PutRolePolicy", {"roleName": "app"}, [ACCESS]),

    ("a key will be deleted", ALICE, "kms", "ScheduleKeyDeletion", {"keyId": "1234abcd", "pendingWindowInDays": 7}, [KEY]),
    ("a key is disabled", BOB, "kms", "DisableKey", {"keyId": "1234abcd"}, [KEY]),
    ("a developer tries to disable a key, and may not", BOB, "kms", "DisableKey", None, [KEY], REFUSED),
    ("others may use a key", ALICE, "kms", "PutKeyPolicy", {"keyId": "1234abcd", "policyName": "default"}, [KEY]),
    ("the deploy role deletes an old key", DEPLOY, "kms", "ScheduleKeyDeletion", {"keyId": "1234abcd"}, []),
    ("a key is enabled again", ALICE, "kms", "EnableKey", {"keyId": "1234abcd"}, []),

    ("a bucket gets another policy", ALICE, "s3", "PutBucketPolicy", {**BUCKET, "policy": "", "bucketPolicy": {}}, [BUCKET_OPENED]),
    ("a bucket gets a public list", BOB, "s3", "PutBucketAcl", {**BUCKET, "acl": "", "x-amz-acl": "public-read"}, [BUCKET_OPENED]),
    ("a developer tries to change the policy of a bucket, and may not", BOB, "s3", "PutBucketPolicy", BUCKET, [BUCKET_OPENED], REFUSED),
    ("the protection of a bucket is removed", ALICE, "s3", "DeleteBucketPublicAccessBlock", BUCKET, [BUCKET_OPENED]),
    ("one of its four settings is switched off", ALICE, "s3", "PutBucketPublicAccessBlock",
     public_access(**{**ALL_ON, "BlockPublicPolicy": False}), [BUCKET_OPENED]),
    ("one of its four settings is left out", ALICE, "s3", "PutBucketPublicAccessBlock",
     public_access(BlockPublicAcls=True, IgnorePublicAcls=True, BlockPublicPolicy=True), [BUCKET_OPENED]),
    ("the protection of a bucket is switched on", ALICE, "s3", "PutBucketPublicAccessBlock", public_access(**ALL_ON), []),
    ("the protection of the whole account is removed", ALICE, "s3", "DeleteAccountPublicAccessBlock", None, [BUCKET_OPENED]),
    ("the deploy role changes the policy of a bucket", DEPLOY, "s3", "PutBucketPolicy", {**BUCKET, "policy": ""}, []),
    ("a new bucket", BOB, "s3", "CreateBucket", BUCKET, []),

    ("an alert is switched off", ALICE, "events", "DisableRule", rule("account-alerts-root-used"), [ALERTS]),
    ("an alert is switched off by the deploy role", DEPLOY, "events", "DisableRule", rule("account-alerts-root-used"), [ALERTS]),
    ("an alert goes nowhere", ALICE, "events", "RemoveTargets", {"rule": "account-alerts-root-used", "ids": ["email"]}, [ALERTS]),
    ("the topic is deleted", ALICE, "sns", "DeleteTopic",
     {"topicArn": f"arn:aws:sns:ap-south-1:{ACCOUNT}:account-alerts"}, [ALERTS]),
    ("a developer tries to delete the topic, and may not", BOB, "sns", "DeleteTopic",
     {"topicArn": f"arn:aws:sns:ap-south-1:{ACCOUNT}:account-alerts"}, [ALERTS], REFUSED),
    ("an address is removed", ALICE, "sns", "Unsubscribe",
     {"subscriptionArn": f"arn:aws:sns:ap-south-1:{ACCOUNT}:account-alerts:0a1b2c3d"}, [ALERTS]),
    ("the role of the alerts is deleted", ALICE, "iam", "DeleteRole", {"roleName": "account-alerts"}, [ALERTS]),
    ("the role of the alerts gets a tag, as a test", ALICE, "iam", "TagRole", {"roleName": "account-alerts"}, [ALERTS]),
    ("the role of the alerts loses its rights, by the deploy role", DEPLOY, "iam", "DeleteRolePolicy",
     {"roleName": "account-alerts", "policyName": "send-alerts"}, [ALERTS]),
    ("another rule is switched off", ALICE, "events", "DisableRule", rule("nightly-report"), []),
    ("another topic is deleted", ALICE, "sns", "DeleteTopic", {"topicArn": f"arn:aws:sns:ap-south-1:{ACCOUNT}:my-account-alerts"}, []),
]

FINDINGS = [
    ("GuardDuty finds stolen keys", "UnauthorizedAccess:IAMUser/InstanceCredentialExfiltration.OutsideAWS", 8, [THREAT]),
    ("GuardDuty finds an attack in several steps", "AttackSequence:IAM/CompromisedCredentials", 9.0, [THREAT]),
    ("GuardDuty sees a scan from the internet", "Recon:EC2/PortProbeUnprotectedPort", 2, []),
    ("GuardDuty sees something unusual", "Behavior:EC2/NetworkPortUnusual", 5.0, []),
]

DETAIL_TYPES = {"AwsApiCall": "AWS API Call via CloudTrail", "AwsServiceEvent": "AWS Service Event via CloudTrail",
                "AwsConsoleSignIn": "AWS Console Sign In via CloudTrail"}


def envelope(service, detail_type, region, detail):
    """How EventBridge wraps an event."""
    return {"version": "0", "id": "7bf73129-1428-4cd3-a780-95db273d1602", "detail-type": detail_type,
            "source": f"aws.{service}", "account": ACCOUNT, "time": "2026-12-27T09:00:12Z", "region": region,
            "resources": [], "detail": detail}


def samples():
    """Yields what happens, the event, and the alerts it has to raise."""
    for what, who, service, action, parameters, alerts, *more in CLOUDTRAIL:
        record = {
            "eventVersion": "1.11", "userIdentity": who, "eventTime": "2026-12-27T09:00:00Z",
            "eventSource": f"{service}.amazonaws.com", "eventName": action,
            # IAM is one service for all regions, and records everything in this one.
            "awsRegion": "us-east-1" if service == "iam" else "ap-south-1",
            "sourceIPAddress": "192.0.2.10", "userAgent": "aws-cli/2.33.0", "requestParameters": parameters,
            "responseElements": None, "eventID": "2f1b6a5e-6f0c-4c1e-9d3a-0123456789ab", "readOnly": False,
            "eventType": "AwsApiCall", "managementEvent": True, "recipientAccountId": ACCOUNT,
            "eventCategory": "Management", **(more[0] if more else {}),
        }
        yield what, envelope(service, DETAIL_TYPES[record["eventType"]], record["awsRegion"], record), alerts

    for what, kind, severity, alerts in FINDINGS:
        yield what, envelope("guardduty", "GuardDuty Finding", "ap-south-1", {
            "schemaVersion": "2.0", "accountId": ACCOUNT, "region": "ap-south-1", "partition": "aws", "id": "16afba5c",
            "arn": f"arn:aws:guardduty:ap-south-1:{ACCOUNT}:detector/12abc34d/finding/16afba5c", "type": kind,
            "service": {"serviceName": "guardduty", "detectorId": "12abc34d", "count": 1, "archived": False},
            "severity": severity, "createdAt": "2026-12-27T08:50:00Z", "updatedAt": "2026-12-27T08:55:00Z",
            "title": what, "description": f"{what}.",
        }), alerts
