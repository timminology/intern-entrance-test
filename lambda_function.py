import boto3
import urllib.request
import json
import time

# Initialize AWS clients
iam = boto3.client('iam')
ec2 = boto3.client('ec2')
ssm = boto3.client('ssm')

def lambda_handler(event, context):
    prefix = event.get('prefix') # e.g., "candidate01"
    
    if not prefix:
        return {"status": "ERROR", "message": "Missing 'prefix' in the test event payload."}
        
    report_card = {
        "candidate_prefix": prefix,
        "results": {}
    }
    
    # -----------------------------------------------------------------
    # Step 1: Validate IAM Role & Policies
    # -----------------------------------------------------------------
    role_name = f"{prefix}-ssm-role"
    try:
        iam.get_role(RoleName=role_name)
        attached_policies = iam.list_attached_role_policies(RoleName=role_name)
        policies = [p['PolicyName'] for p in attached_policies['AttachedPolicies']]
        
        if "AmazonSSMManagedInstanceCore" in policies:
            report_card["results"]["Step 1: IAM Role Creation"] = "PASSED"
        else:
            report_card["results"]["Step 1: IAM Role Creation"] = "FAILED (Missing 'AmazonSSMManagedInstanceCore' policy)"
    except iam.exceptions.NoSuchEntityException:
        report_card["results"]["Step 1: IAM Role Creation"] = f"FAILED (Role '{role_name}' does not exist)"
    except Exception as e:
        report_card["results"]["Step 1: IAM Role Creation"] = f"ERROR ({str(e)})"

    # Fetch instance configuration state to aid downstream checks
    instance = get_candidate_instance(prefix)
    
    # -----------------------------------------------------------------
    # Step 2: Validate EC2 Instance Role Attachment
    # -----------------------------------------------------------------
    if not instance:
        report_card["results"]["Step 2: EC2 Provisioning Verification"] = f"FAILED (No running instance tagged '{prefix}-web-server')"
        report_card["results"]["Step 3: Route Table IGW Routing Setup"] = "SKIPPED"
        report_card["results"]["Step 4: S3 Asset Download"] = "SKIPPED"
        report_card["results"]["Step 5: Apache Public Web Server"] = "SKIPPED"
        return report_card
        
    iam_profile = instance.get('IamInstanceProfile')
    if iam_profile and role_name in iam_profile['Arn']:
        report_card["results"]["Step 2: EC2 Provisioning Verification"] = "PASSED"
    else:
        report_card["results"]["Step 2: EC2 Provisioning Verification"] = f"FAILED (Instance exists, but unique role '{role_name}' is not attached)"

    # -----------------------------------------------------------------
    # Step 3: Inspect Custom Route Table Configurations (The New Check)
    # -----------------------------------------------------------------
    try:
        rt_response = ec2.describe_route_tables(Filters=[
            {'Name': 'tag:Name', 'Values': [f"{prefix}-route-table"]}
        ])
        
        has_public_route = False
        if rt_response['RouteTables']:
            routes = rt_response['RouteTables'][0]['Routes']
            for route in routes:
                if route.get('DestinationCidrBlock') == '0.0.0.0/0' and route.get('GatewayId', '').startswith('igw-'):
                    has_public_route = True
                    break
        
        # Verify SSM agent ping status handshake is clean
        instance_id = instance['InstanceId']
        ssm_info = ssm.describe_instance_information(Filters=[{'Key': 'InstanceIds', 'Values': [instance_id]}])
        ssm_online = bool(ssm_info['InstanceInformationList'] and ssm_info['InstanceInformationList'][0]['PingStatus'] == 'Online')

        if has_public_route and ssm_online:
            report_card["results"]["Step 3: Route Table IGW Routing Setup"] = "PASSED"
        elif has_public_route and not ssm_online:
            report_card["results"]["Step 3: Route Table IGW Routing Setup"] = "FAILED (Route added, but SSM agent is registering offline. Wait 1 minute or check instance logs.)"
            report_card["results"]["Step 4: S3 Asset Download"] = "SKIPPED"
            report_card["results"]["Step 5: Apache Public Web Server"] = "SKIPPED"
            return report_card
        else:
            report_card["results"]["Step 3: Route Table IGW Routing Setup"] = f"FAILED (Missing 0.0.0.0/0 route pointing to the Internet Gateway inside '{prefix}-route-table')"
            report_card["results"]["Step 4: S3 Asset Download"] = "SKIPPED"
            report_card["results"]["Step 5: Apache Public Web Server"] = "SKIPPED"
            return report_card
    except Exception as e:
        report_card["results"]["Step 3: Route Table IGW Routing Setup"] = f"ERROR ({str(e)})"
        return report_card

    # -----------------------------------------------------------------
    # Step 4: Validate Private S3 Asset Copy
    # -----------------------------------------------------------------
    try:
        cmd = ssm.send_command(
            InstanceIds=[instance_id],
            DocumentName="AWS-RunShellScript",
            Parameters={'commands': ['[ -f /var/www/html/index.html ] && echo "FOUND" || echo "MISSING"']}
        )
        time.sleep(5) 
        output = ssm.get_command_invocation(CommandId=cmd['Command']['CommandId'], InstanceId=instance_id)
        
        if "FOUND" in output['StandardOutputContent']:
            report_card["results"]["Step 4: S3 Asset Download"] = "PASSED"
        else:
            report_card["results"]["Step 4: S3 Asset Download"] = "FAILED (index.html not found in /var/www/html/)"
    except Exception as e:
        report_card["results"]["Step 4: S3 Asset Download"] = f"ERROR ({str(e)})"

    # -----------------------------------------------------------------
    # Step 5: Validate Apache Server Delivery (Port 80)
    # -----------------------------------------------------------------
    public_ip = instance.get('PublicIpAddress')
    if not public_ip:
        report_card["results"]["Step 5: Apache Public Web Server"] = "FAILED (Instance does not have a public IP address)"
    else:
        try:
            url = f"http://{public_ip}"
            with urllib.request.urlopen(url, timeout=3) as r:
                if r.getcode() == 200:
                    report_card["results"]["Step 5: Apache Public Web Server"] = "PASSED"
        except Exception:
            report_card["results"]["Step 5: Apache Public Web Server"] = f"FAILED (Could not hit http://{public_ip} on port 80. Check Security Groups/Apache Status)"

    return report_card

def get_candidate_instance(prefix):
    res = ec2.describe_instances(Filters=[
        {'Name': 'tag:Name', 'Values': [f"{prefix}-web-server"]},
        {'Name': 'instance-state-name', 'Values': ['running']}
    ])
    for reservation in res['Reservations']:
        for instance in reservation['Instances']:
            return instance
    return None