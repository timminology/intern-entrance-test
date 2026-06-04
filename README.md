# 📋 Project Overview
This repository houses the automated evaluation and infrastructure framework for the **AWS Cloud Foundations Internship Challenge**. The framework is engineered to uncover raw, high-potential talent with minimal to no prior cloud experience by evaluating logical problem-solving, attention to detail, and general technical adaptability.

The project is split into two primary components: a pre-baked, multi-tenant candidate sandbox environment and an automated, serverless grading engine.

Time Limit per candidate: **30 minutes**\
Minimum Passed Tasks to move to the next stage: **3/5**

## 🏗️ Architecture Blueprint
The project implements a classic hub-and-spoke administration model within a single AWS region:

The project implements a classic hub-and-spoke administration model within a single AWS region, streamlined specifically to eliminate overwhelming networking blockers for beginners:

* **The Spoke (Candidate Infrastructure):** Each candidate is allocated an isolated, pre-routed public subnet (`<prefix>-subnet`) and a preset firewall group (`<prefix>-archive-bucket`). Candidates perform quick platform validation tasks via AWS CloudShell, launch a basic virtual machine, assign an IAM service profile, and manage a storage tracking sandbox (`<prefix>-archive-bucket`) according to their assigned anti-leakage option variant (**Option A** or **Option B**).
* **The Hub (The Grading Suite):** A central AWS Lambda function (`central-candidate-grader`) acts as an automated proctor. When triggered with a candidate's prefix and option variant, it uses the AWS SDK (`boto3`) to dynamically audit the candidate's IAM roles, instance run states, and S3 storage lifecycle setups, generating an instant, objective evaluation report.

## 🧪 Infrastructure Validation Flow
The grading engine runs **independent, modular checks**. A failure on one task will not cascade or prevent a candidate from scoring points on others.

```mermaid
graph TD
    %% Define Styles
    classDef startEnd fill:#f9f,stroke:#333,stroke-width:2px;
    classDef pass fill:#d4edda,stroke:#28a745,stroke-width:2px,color:#155724;
    classDef fail fill:#f8d7da,stroke:#dc3545,stroke-width:2px,color:#721c24;
    classDef process fill:#e2e3e5,stroke:#383d41,stroke-width:2px;

    Start([Proctor Triggers Grader]) --> Init[Parse Candidate Prefix & Variant]
    
    %% Task 3 Audit
    Init --> T3{Task 3: EC2 Active?}
    T3 -->|Yes: Running & Named| T3Pass[Task 3: PASSED]:::pass
    T3 -->|No: Missing/Stopped| T3Fail[Task 3: FAILED]:::fail

    %% Task 4 Audit
    Init --> T4Var{Check Variant Type}
    T4Var -->|Variant A| T4A{Bucket Deleted?}
    T4A -->|Yes: 404/NoSuchBucket| T4APass[Task 4: PASSED]:::pass
    T4A -->|No: Bucket Exists| T4AFail[Task 4: FAILED]:::fail

    T4Var -->|Variant B| T4B{1-Day Lifecycle Rule?}
    T4B -->|Yes: Valid Rule Config| T4BPass[Task 4: PASSED]:::pass
    T4B -->|No: Mismatch/Missing| T4BFail[Task 4: FAILED]:::fail

    %% Task 5 Audit
    Init --> T5{Task 5: IAM Role Ok?}
    T5 -->|Yes: Exists with Core SSM Policy| T5Pass[Task 5: PASSED]:::pass
    T5 -->|No: Missing Role or Policy| T5Fail[Task 5: FAILED]:::fail

    %% Compilation
    T3Pass & T3Fail & T4APass & T4AFail & T4BPass & T4BFail & T5Pass & T5Fail --> Report[COMPILE EVALUATION REPORT CARD]:::process
```

### Note: Tasks 1 and 2 run purely inside the candidate's local CloudShell session environment and are validated directly by the proctor via written or email.

## 🛠️ Technology Stack

<ins>Infrastructure as Code</ins>: Terraform (used for provisioning the pre-baked baseline VPC networking topology, automated grading Lambda function, random flag generation entities, and candidate sandbox target allocations).

<ins>Compute & Execution</ins>: AWS Lambda (Python 3.11) utilizing the native AWS SDK for Python (`boto3`) to dynamically query, describe, and audit target API components across candidate infrastructure environments.

<ins>Environment Interaction Tools</ins>: AWS CloudShell (provides a browser-based, pre-authenticated Linux terminal environment for candidates to complete local system diagnostics and customization exercises without complex configuration).

<ins>Hosting & Storage Ecosystem</ins>: Amazon EC2 (running Amazon Linux 2023 for student instance deployments), Amazon VPC (supplying isolated networks), AWS IAM (handling identity profiles), and Amazon S3 (driving candidate storage lifecycle and object management challenges).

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


# 🔑 Task Passing Conditions

## Task 1: Reading Files in Linux
<ins>Passing Condition (Set A)</ins>: The body of the email must contain the precise, unique CPU model string retrieved from CloudShell (e.g., containing strings like `AMD EPYC` or `Intel Xeon` depending on the underlying AWS CloudShell host architecture).

<ins>Passing Condition (Set B)</ins>: The body of the email must contain the exact platform declaration string copied from the environment metadata file: `PLATFORM_ID="amzn"`.

## Task 2: Editting Files in Linux
<ins>What Proctor looks for</ins>: The correct structural file modification inside the candidate's live AWS CloudShell storage environment.

<ins>Passing Condition (Set A)</ins>: The candidate must successfully append a local host mapping string to the network configuration file. The last line of `/etc/hosts` must read exactly: `127.0.0.1 <prefix>-testsite.local`.

<ins>Passing Condition (Set B)</ins>: The candidate must successfully append a custom greeting message string to the message-of-the-day template. The last line of `/etc/motd` must read exactly: `Welcome to <prefix> Cloud Sandbox Server`.

## Task 3: EC2 Provisioning Verification
<ins>What Lambda looks for</ins>: A running EC2 instance with an active tag where 

```
Key=Name
Value=<prefix>-web-server
```

<ins>Passing Condition</ins>: The must have the correct **Name Tag** and is running the set specifications.

## Task 4: Storage & Deletion Management
<ins>What Lambda looks for</ins>: The final structural state of the candidate's personal S3 sandbox resource bucket named `<prefix>-archive-bucket`.

<ins>Passing Condition (Option A)</ins>: The Lambda function issues a backend `head_bucket` API call targeting the resource. To pass, AWS must throw a `NoSuchBucket` error code (404), proving the candidate successfully retrieved the file and completely wiped the storage infrastructure to prevent ongoing cloud costs. *(The proctor will also check that the candidate extracted the exact batch-generated `SECRET_MSG` text string)*.

<ins>Passing Condition (Option B)</ins>: The Lambda function issues a `get_bucket_lifecycle_configuration` API call against the active bucket. To pass, the evaluation script must find an enabled rule matching the ID string `<prefix>-expire-rule` with its active `Expiration` threshold parameters set exactly to `Days = 1`.

## Task 5: IAM Role Creation
<ins>What Lambda looks for</ins> : An IAM Role named exactly **\<prefix>-ssm-role**.

<ins>Passing Condition</ins>: The role must exist, and its list of attached policies must include the AWS-managed policy **AmazonSSMManagedInstanceCore**.

## To Run Lambda Checker Function 
1. In Lambda Function > Test
2. Create Test Event

```Event JSON:
{
  "prefix": "tavera-timothy"
  "variant": "<A | B>"
}
```
3. Save Test Event and Run


## Cleanup after a candidate is done
1. Delete EC2 instance
2. Delete IAM Role