import json
import boto3

ec2 = boto3.client('ec2')
s3 = boto3.client('s3')
iam = boto3.client('iam')

def lambda_handler(event, context):
    prefix = event.get('prefix', '').strip()
    if not prefix:
        return {"statusCode": 400, "body": "Missing 'prefix' parameter."}
        
    # Detect if we are tracking Option A or Option B via an optional event flag
    # Defaulting to checking Option B if not specified
    variant = event.get('variant', 'B').upper() 
        
    report_card = {
        "candidate_prefix": prefix,
        "results": {
            "Task 3: EC2 Instance Setup": "FAILED (Not Found)",
            "Task 4: S3 Objective": "FAILED",
            "Task 5: IAM SSM Role Validation": "FAILED"
        }
    }
    
    # -----------------------------------------------------------------
    # TASK 3: EC2 Verification
    # -----------------------------------------------------------------
    try:
        instances = ec2.describe_instances(
            Filters=[
                {'Name': 'tag:Name', 'Values': [f"{prefix}-web-server"]},
                {'Name': 'instance-state-name', 'Values': ['running']}
            ]
        )
        reservations = instances.get('Reservations', [])
        if reservations and len(reservations[0]['Instances']) > 0:
            report_card["results"]["Task 3: EC2 Instance Setup"] = "PASSED"
    except Exception as e:
        report_card["results"]["Task 3: EC2 Instance Setup"] = f"ERROR ({str(e)})"

    # -----------------------------------------------------------------
    # TASK 4: S3 Conditional Verification (Option A vs Option B)
    # -----------------------------------------------------------------
    bucket_name = f"{prefix}-archive-bucket"
    
    if variant == 'A':
        # OPTION A PASSING CONDITION: The bucket must be completely deleted/gone
        try:
            s3.head_bucket(Bucket=bucket_name)
            report_card["results"]["Task 4: S3 Objective"] = "FAILED (Bucket still exists, candidate forgot to delete it)"
        except s3.exceptions.NoSuchBucket:
            report_card["results"]["Task 4: S3 Objective"] = "PASSED (Bucket successfully deleted - Verify Secret Message)"
        except Exception as e:
            if "404" in str(e): # Handle fallback generic 404 client codes
                report_card["results"]["Task 4: S3 Objective"] = "PASSED (Bucket successfully deleted - Verify Secret Message)"
            else:
                report_card["results"]["Task 4: S3 Objective"] = f"ERROR ({str(e)})"
                
    else:
        # OPTION B PASSING CONDITION: Bucket exists and has active 1-day expiration lifecycle rule
        try:
            lifecycle = s3.get_bucket_lifecycle_configuration(Bucket=bucket_name)
            rules = lifecycle.get('Rules', [])
            
            rule_passed = False
            for rule in rules:
                if f"{prefix}-expire-rule" in rule.get('ID', '') and 'Expiration' in rule:
                    if rule['Expiration'].get('Days') == 1 and rule['Status'] == 'Enabled':
                        rule_passed = True
                        break
            
            if rule_passed:
                report_card["results"]["Task 4: S3 Objective"] = "PASSED (Lifecycle rule configured correctly)"
            else:
                report_card["results"]["Task 4: S3 Objective"] = "FAILED (Lifecycle rule configuration mismatch)"
        except s3.exceptions.NoSuchBucket:
            report_card["results"]["Task 4: S3 Objective"] = "FAILED (Archive bucket not found)"
        except Exception as e:
            if "NoSuchLifecycleConfiguration" in str(e):
                report_card["results"]["Task 4: S3 Objective"] = "FAILED (No Lifecycle rules found on bucket)"
            else:
                report_card["results"]["Task 4: S3 Objective"] = f"ERROR ({str(e)})"

    # -----------------------------------------------------------------
    # TASK 5: IAM Role Verification
    # -----------------------------------------------------------------
    try:
        role_name = f"{prefix}-ssm-role"
        iam.get_role(RoleName=role_name)
        attached_policies = iam.list_attached_role_policies(RoleName=role_name)
        policies = attached_policies.get('AttachedPolicies', [])
        
        has_ssm_policy = any(
            p['PolicyArn'] == 'arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore' 
            for p in policies
        )
        
        if has_ssm_policy:
            report_card["results"]["Task 5: IAM SSM Role Validation"] = "PASSED"
        else:
            report_card["results"]["Task 5: IAM SSM Role Validation"] = "FAILED (Missing AmazonSSMManagedInstanceCore policy)"
            
    except iam.exceptions.NoSuchEntityException:
        report_card["results"]["Task 5: IAM SSM Role Validation"] = "FAILED (Role does not exist)"
    except Exception as e:
        report_card["results"]["Task 5: IAM SSM Role Validation"] = f"ERROR ({str(e)})"

    return {
        "statusCode": 200,
        "body": report_card
    }