terraform {
  required_version = ">= 1.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-southeast-1" # Adjust to your testing region
}

# Variable populated by your terraform.tfvars file
variable "candidate_names" {
  type        = list(string)
  description = "List of unique candidate prefixes"
}

# =====================================================================
# 1. SHARED S3 STORAGE (Common asset source)
# =====================================================================
resource "aws_s3_bucket" "shared_assets" {
  bucket_prefix = "intern-challenge-shared-assets-"
  force_destroy = true 
}

resource "aws_s3_bucket_public_access_block" "private_gate" {
  bucket = aws_s3_bucket.shared_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "index_html" {
  bucket       = aws_s3_bucket.shared_assets.id
  key          = "index.html"
  content      = "<h1>Hello World! Candidate Web Server Is Working.</h1>"
  content_type = "text/html"
}

# =====================================================================
# 2. GLOBAL NETWORKING FOUNDATION
# =====================================================================
resource "aws_vpc" "shared_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "intern-challenge-shared-vpc" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.shared_vpc.id
  tags   = { Name = "intern-challenge-shared-igw" }
}

# =====================================================================
# 3. DYNAMIC CANDIDATE INFRASTRUCTURE (/26 Allocation Loop)
# =====================================================================

locals {
  candidates = toset(var.candidate_names)
}

# Dedicated Subnet per candidate using a /26 mask (64 IPs per block)
resource "aws_subnet" "candidate_subnet" {
  for_each                = local.candidates
  vpc_id                  = aws_vpc.shared_vpc.id
  cidr_block              = cidrsubnet(aws_vpc.shared_vpc.cidr_block, 10, index(var.candidate_names, each.key) + 1)
  map_public_ip_on_launch = true
  availability_zone       = "ap-southeast-1a"

  tags = { Name = "${each.key}-subnet" }
}

# Dedicated Route Table per candidate (NOW COMPLETELY BLANK)
# The candidate must manually add the 0.0.0.0/0 route pointing to the IGW!
resource "aws_route_table" "candidate_rt" {
  for_each = local.candidates
  vpc_id   = aws_vpc.shared_vpc.id

  # Note: The route block is empty. This forces candidates to learn routing rules.

  tags = { Name = "${each.key}-route-table" }
}

# Pre-associated for the candidate so they only focus on the routing definition logic
resource "aws_route_table_association" "candidate_assoc" {
  for_each       = local.candidates
  subnet_id      = aws_subnet.candidate_subnet[each.key].id
  route_table_id = aws_route_table.candidate_rt[each.key].id
}

# Isolated Security Group per candidate
resource "aws_security_group" "candidate_sg" {
  for_each    = local.candidates
  name        = "${each.key}-security-group"
  description = "Security Group for ${each.key}"
  vpc_id      = aws_vpc.shared_vpc.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"] # Required for SSM agent outbound tracking handshake
  }

  tags = { Name = "${each.key}-security-group" }
}

# =====================================================================
# 4. CENTRAL AUTOMATED GRADER (Lambda)
# =====================================================================
resource "aws_iam_role" "grader_lambda_role" {
  name = "central-grader-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_execution" {
  role       = aws_iam_role.grader_lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_policy" "grader_permissions" {
  name        = "central-grader-permissions"
  description = "Allows the grading lambda to audit sandbox resources."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:ListAttachedRolePolicies",
          "ec2:DescribeInstances",
          "ec2:DescribeRouteTables",
          "ssm:DescribeInstanceInformation",
          "ssm:SendCommand",
          "ssm:GetCommandInvocation"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_grader_attach" {
  role       = aws_iam_role.grader_lambda_role.name
  policy_arn = aws_iam_policy.grader_permissions.arn
}

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda_function.py"
  output_path = "${path.module}/lambda_function.zip"
}

resource "aws_lambda_function" "grader" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "central-candidate-grader"
  role             = aws_iam_role.grader_lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.11"
  timeout          = 15 
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
}

# =====================================================================
# 5. ENVIRONMENT OUTPUT DATA
# =====================================================================
output "common_s3_bucket_name" {
  value = aws_s3_bucket.shared_assets.id
}

output "shared_internet_gateway_id" {
  description = "Provide this ID to the candidates so they can route their traffic to it"
  value       = aws_internet_gateway.igw.id
}