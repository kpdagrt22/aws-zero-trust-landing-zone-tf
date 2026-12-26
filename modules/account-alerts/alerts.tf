# What the alerts look for, and what they say. tests/events runs sample events through
# all of this with the matcher that AWS uses itself.

locals {
  # Only a role has this field, and "anything-but" is never true for a missing field.
  # Without "exists", changes by a user or the root user would be lost.
  by_others = length(var.expected_role_arns) == 0 ? null : {
    userIdentity = {
      sessionContext = {
        sessionIssuer = {
          arn = [{ "anything-but" = sort(var.expected_role_arns) }, { exists = false }]
        }
      }
    }
  }

  # A setting that is not in the request is off.
  off = [false, "false", { exists = false }]

  patterns = {
    # Not what AWS does by itself in the name of the root user.
    root-used = {
      "detail-type" = [{ suffix = " via CloudTrail" }]
      detail = {
        eventType    = [{ "anything-but" = ["AwsServiceEvent"] }]
        userIdentity = { type = ["Root"], invokedBy = [{ exists = false }] }
      }
    }

    records-changed = {
      source = ["aws.cloudtrail", "aws.config", "aws.ec2", "aws.guardduty", "aws.securityhub"]
      detail = {
        eventName = [
          # CloudTrail
          "DeleteEventDataStore", "DeleteTrail", "PutEventSelectors", "StopEventDataStoreIngestion",
          "StopLogging", "UpdateTrail",
          # AWS Config
          "DeleteConfigurationRecorder", "DeleteDeliveryChannel", "PutConfigurationRecorder",
          "StopConfigurationRecorder",
          # Flow logs of a network
          "DeleteFlowLogs",
          # GuardDuty. Filters and lists of trusted addresses can hide findings.
          "CreateFilter", "CreateIPSet", "CreateTrustedEntitySet", "DeleteDetector",
          "DisassociateFromAdministratorAccount", "StopMonitoringMembers", "UpdateDetector",
          "UpdateFilter", "UpdateIPSet", "UpdateTrustedEntitySet",
          # Security Hub
          "BatchDisableStandards", "DisableImportFindingsForProduct", "DisableSecurityHub",
          "DisableSecurityHubV2",
        ]
      }
    }

    access-changed = {
      source = ["aws.iam"]
      detail = merge(local.by_others, {
        eventName = [
          # Who can sign in, and how
          "AddClientIDToOpenIDConnectProvider", "AddUserToGroup", "CreateAccessKey", "CreateLoginProfile",
          "CreateOpenIDConnectProvider", "CreateRole", "CreateSAMLProvider",
          "CreateServiceSpecificCredential", "CreateUser", "DeactivateMFADevice", "UpdateAssumeRolePolicy", "UpdateLoginProfile", "UpdateSAMLProvider",
          # What they may do
          "AttachGroupPolicy", "AttachRolePolicy", "AttachUserPolicy", "CreatePolicyVersion",
          "DeleteGroupPolicy", "DeleteRolePermissionsBoundary", "DeleteRolePolicy",
          "DeleteUserPermissionsBoundary", "DeleteUserPolicy", "DetachGroupPolicy", "DetachRolePolicy",
          "DetachUserPolicy", "PutGroupPolicy", "PutRolePermissionsBoundary", "PutRolePolicy",
          "PutUserPermissionsBoundary", "PutUserPolicy", "SetDefaultPolicyVersion",
        ]
      })
    }

    key-changed = {
      source = ["aws.kms"]
      detail = merge(local.by_others, {
        eventName = ["DeleteImportedKeyMaterial", "DisableKey", "PutKeyPolicy", "ScheduleKeyDeletion"]
      })
    }

    # A change that switches the protection against public access on is no reason for an alert.
    bucket-opened = {
      source = ["aws.s3"]
      detail = merge(local.by_others, {
        "$or" = concat(
          [{
            eventName = [
              "DeleteAccountPublicAccessBlock", "DeleteBucketPolicy", "DeleteBucketPublicAccessBlock",
              "PutBucketAcl", "PutBucketPolicy", "PutBucketReplication", "PutBucketWebsite",
            ]
          }],
          [for setting in ["BlockPublicAcls", "BlockPublicPolicy", "IgnorePublicAcls", "RestrictPublicBuckets"] : {
            eventName         = ["PutAccountPublicAccessBlock", "PutBucketPublicAccessBlock"]
            requestParameters = { PublicAccessBlockConfiguration = { (setting) = local.off } }
          }],
        )
      })
    }

    threat-found = {
      source        = ["aws.guardduty"]
      "detail-type" = ["GuardDuty Finding"]
      detail        = { severity = [{ numeric = [">=", 7] }] }
    }

    # Also for the expected roles.
    alerts-changed = {
      source = ["aws.events", "aws.iam", "aws.sns"]
      detail = {
        "$or" = [
          {
            eventName         = ["DeleteRule", "DisableRule", "PutRule"]
            requestParameters = { name = [{ prefix = "${var.name}-" }] }
          },
          {
            eventName         = ["PutTargets", "RemoveTargets"]
            requestParameters = { rule = [{ prefix = "${var.name}-" }] }
          },
          {
            eventName         = ["AddPermission", "DeleteTopic", "RemovePermission", "SetTopicAttributes"]
            requestParameters = { topicArn = [{ suffix = ":${var.name}" }] }
          },
          {
            eventName         = ["SetSubscriptionAttributes", "Unsubscribe"]
            requestParameters = { subscriptionArn = [{ wildcard = "*:${var.name}:*" }] }
          },
          {
            eventSource       = ["iam.amazonaws.com"]
            requestParameters = { roleName = [var.name] }
          },
        ]
      }
    }
  }

  titles = {
    root-used       = "Somebody used the root user of the account."
    records-changed = "Somebody changed what is recorded about the account."
    access-changed  = "Somebody changed who has access to the account."
    key-changed     = "Somebody disabled or deleted an encryption key, or changed who may use it."
    bucket-opened   = "Somebody changed who can reach a bucket."
    threat-found    = "GuardDuty found a serious threat."
    alerts-changed  = "Somebody changed the alerts of the account."
  }

  # What the change was made to. A field that is not in the event leaves nothing behind.
  changed = {
    root-used = { signin = "$.detail.responseElements.ConsoleLogin" }
    records-changed = {
      name     = "$.detail.requestParameters.name"
      trail    = "$.detail.requestParameters.trailName"
      recorder = "$.detail.requestParameters.configurationRecorderName"
      detector = "$.detail.requestParameters.detectorId"
    }
    access-changed = {
      role   = "$.detail.requestParameters.roleName"
      user   = "$.detail.requestParameters.userName"
      group  = "$.detail.requestParameters.groupName"
      policy = "$.detail.requestParameters.policyArn"
    }
    key-changed   = { key = "$.detail.requestParameters.keyId" }
    bucket-opened = { bucket = "$.detail.requestParameters.bucketName" }
    alerts-changed = {
      rule         = "$.detail.requestParameters.name"
      targets      = "$.detail.requestParameters.rule"
      topic        = "$.detail.requestParameters.topicArn"
      subscription = "$.detail.requestParameters.subscriptionArn"
      role         = "$.detail.requestParameters.roleName"
    }
  }

  readme = "https://github.com/kpdagrt22/aws-zero-trust-landing-zone-tf/blob/main/modules/account-alerts/README.md"

  messages = merge(
    {
      for alert, fields in local.changed : alert => {
        paths = merge(fields, {
          account = "$.account"
          action  = "$.detail.eventName"
          error   = "$.detail.errorCode"
          event   = "$.detail.eventID"
          from    = "$.detail.sourceIPAddress"
          region  = "$.detail.awsRegion"
          service = "$.detail.eventSource"
          time    = "$.detail.eventTime"
          who     = "$.detail.userIdentity.arn"
        })
        lines = [
          local.titles[alert],
          "What: <action> (<service>)",
          "${alert == "root-used" ? "Sign-in" : "Changed"}: ${join(" ", [for field in keys(fields) : "<${field}>"])}",
          "Who: <who>",
          "From: <from>",
          "When: <time>",
          "Where: account <account>, region <region>",
          "Error, if it did not work: <error>",
          "What to do: ${local.readme}#${alert}",
          "The whole record: aws cloudtrail lookup-events --region <region> --lookup-attributes AttributeKey=EventId,AttributeValue=<event>",
        ]
      }
    },
    {
      threat-found = {
        paths = {
          account     = "$.account"
          description = "$.detail.description"
          detector    = "$.detail.service.detectorId"
          finding     = "$.detail.id"
          region      = "$.region"
          severity    = "$.detail.severity"
          time        = "$.detail.updatedAt"
          type        = "$.detail.type"
        }
        lines = [
          local.titles["threat-found"],
          "What: <type>, severity <severity> of 10",
          "<description>",
          "When: <time>",
          "Where: account <account>, region <region>",
          "What to do: ${local.readme}#threat-found",
          "The whole finding: aws guardduty get-findings --region <region> --detector-id <detector> --finding-ids <finding>",
        ]
      }
    },
  )
}
