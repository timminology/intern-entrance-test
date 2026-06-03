# 📋 Project Overview
This repository houses the automated evaluation and infrastructure framework for the AWS Cloud Internship Challenge. The project is split into two primary components: a multi-tenant candidate sandbox environment and an automated, serverless grading engine.

The core objective of the challenge is to evaluate a candidate's practical understanding of core AWS networking, security profiles, compute provisioning, and systems management configurations.

Time Limit per candidate: **30 minutes**\
Minimum Passed criteria to move to the next stage: **Step 3**

## 🏗️ Architecture Blueprint
The project implements a classic hub-and-spoke administration model within a single AWS region:

<ins>The Spoke (Candidate Infrastructure)</ins>: Each candidate is allocated an isolated, identical environment segmented by a unique identifier (prefix). They are tasked with manually building a secure IAM role, launching an EC2 instance, modifying a custom VPC Route Table to grant outbound public access, and pulling specific static website assets from a secure S3 bucket to serve publicly over Apache.

<ins>The Hub (The Grading Suite)</ins>: A central AWS Lambda function (central-candidate-grader) acts as an automated proctor. When invoked with a candidate's prefix payload, it uses the AWS SDK (boto3) to dynamically discover, ping, and run remote verification scripts on the candidate's environment via AWS Systems Manager (SSM), outputting a real-time report card.

## 🧪 Infrastructure Validation Flow
The grading script evaluates candidate implementations sequentially through the following logical flow:

```mermaid
graph TD
    %% Define Styles
    classDef startEnd fill:#f9f,stroke:#333,stroke-width:2px;
    classDef pass fill:#d4edda,stroke:#28a745,stroke-width:2px,color:#155724;
    classDef fail fill:#f8d7da,stroke:#dc3545,stroke-width:2px,color:#721c24;
    classDef process fill:#e2e3e5,stroke:#383d41,stroke-width:2px;

    Start([Candidate Prefix Input]) --> Step1[Step 1: Verify IAM Role]
    
    %% Step 1 Logic
    Step1 -->|Passed| Step2[Step 2: Audit EC2 Instance]
    Step1 -->|Failed| FailStop[FAIL / STOP Execution]:::fail
    
    %% Step 2 Logic
    Step2 -->|Passed| Step3[Step 3: Test Routing & SSM]
    Step2 -->|Failed| FailSkip1[FAIL / SKIP REMAINING]:::fail
    
    %% Step 3 Logic
    Step3 -->|Passed| Step4[Step 4: Check S3 Assets]
    Step3 -->|Failed| FailSkip2[FAIL / SKIP REMAINING]:::fail
    
    %% Step 4 Logic
    Step4 -->|Passed| Step5[Step 5: Hit Port 80 Web]
    Step4 -->|Failed| Step5Fail[Step 5: Hit Port 80 Web]
    
    %% Step 5 Logic
    Step5 --> Report[GENERATE COMPLETE REPORT CARD]:::pass
    Step5Fail --> Report
```
## 🛠️ Technology Stack
<ins>Infrastructure as Code</ins>: Terraform (for provisioning the baseline shared assets, S3 source buckets, and the core grading Lambda).

<ins>Compute & Execution</ins>: AWS Lambda (Python), running boto3.

<ins>Configuration Management</ins>: AWS Systems Manager (SSM) Agent for secure, agent-based remote command execution without requiring open SSH ports.

<ins>Hosting Ecosystem</ins>: Amazon EC2 (Amazon Linux), Amazon VPC, Amazon S3.

# 🛠️ Environment Initialization
Follow these steps to initialize, configure, and deploy the central evaluation framework into your AWS account using Terraform.

## Prerequisites
Before you begin, ensure you have the following tools installed and configured on your local machine (or use AWS CloudShell, which has these pre-installed):
1. Terraform ($\ge$ v1.0.0)
2. AWS CLI configured with Administrator permissions
3. Python 3.x

### Step 1: Clone and Navigate to the Project
Open your terminal or CloudShell instance and navigate to the project root directory containing your configuration files

```cd /path/to/your/aws-intern-challenge```

### Step 2: Configure Candidate Credentials and Names (```terraform.tfvars```) 
Create or edit your local ```terraform.tfvars``` file to list out the prefixes of the candidates you want to prepare sandboxes for. This will also create their credentials to access the AWS Console in ```credentials.csv``` :
```
candidates = [
  "lastname1-firstname1",
  "lastname2-firstname2",
  "lastname3-firstname3"
]
```
### Step 3: Initialize Terraform
Run the initialization command. This downloads the necessary AWS provider plugins and sets up the local state tracking mechanism:

```terraform init```

### Step 4: Validate and Plan the Deployment
Generate a dry-run execution plan to verify exactly what resources Terraform will create. Ensure there are no syntax or naming errors:

```terraform plan```

### Step 5: Apply the Infrastructure Configuration

Deploy the architecture into your AWS account. This step will provision the centralized S3 asset bucket, upload the grading script, and build out the target infrastructure components:

```terraform apply```

Note: Wait 1–2 minutes for the deployment to finish. Once complete, Terraform will output the configuration data, including your central Lambda function ARN and the specific S3 bucket name. Share the created  ```credentials.csv``` to the candidates.

### Step 6: Cleanup

After the exam, cleanup all created resources by running the following command:

```terraform destroy```

Note: Wait 1–2 minutes for the deployment to finish. Once complete, validate in the AWS Account that all resources are removed.


# 🔑 Step-by-Step Passing Conditions

## Step 1: IAM Role Creation
<ins>What Lambda looks for</ins> : An IAM Role named exactly **\<prefix>-ssm-role**.

<ins>Passing Condition</ins>: The role must exist, and its list of attached policies must include the AWS-managed policy **AmazonSSMManagedInstanceCore**.

## Step 2: EC2 Provisioning Verification
<ins>What Lambda looks for</ins>: A running EC2 instance with an active tag where 

```
Key=Name
Value=<prefix>-web-server
```

<ins>Passing Condition</ins>: The instance's IamInstanceProfile configuration must be active and mapped directly to the <prefix>-ssm-role created in Step 1.

## Step 3: Route Table IGW Routing Setup
<ins>What Lambda looks for</ins>: A Route Table tagged with Name=\<prefix>-route-table.

<ins>Passing Condition 1</ins>: The Route Table's routing array must contain a destination for ```0.0.0.0/0``` targeting an active Internet Gateway ID (e.g., igw-xxxxxxxx).

<ins>Passing Condition 2</ins>: The AWS Systems Manager service must report the instance's PingStatus as Online. (This proves the outbound network path to the AWS SSM endpoints is fully functional).

## Step 4: S3 Asset Download
<ins>What Lambda looks for</ins>: The presence of the website code on the candidate's server.

<ins>Passing Condition</ins>: Lambda sends an internal SSM RunCommand to the instance executing the shell check: ```[ -f /var/www/html/index.html ]```. To pass, the terminal output returned to Lambda must explicitly contain the string FOUND.

## Step 5: Apache Public Web Server
<ins>What Lambda looks for</ins>: A working, publicly reachable website.

<ins>Passing Condition 1</ins>: The candidate's EC2 instance must have a valid PublicIpAddress assigned.

<ins>Passing Condition 2</ins>: The Lambda function runs a standard Python network request (urllib.request.urlopen) targeting http://\<candidate-public-ip>. The request must return a successful HTTP status code of 200 within a 3-second timeout window. (This automatically proves Apache is running, the file was moved to /var/www/html/, and Inbound Port 80 is wide open in the Security Group).

## To Run Lambda Checker Function 
1. In Lambda Function > Test
2. Create Test Event

```Event JSON:
{
  "prefix": "tavera-timothy"
}
```
3. Save Test Event and Run


## Cleanup after a candidate is done
1. Delete EC2 instance
2. Delete IAM Role