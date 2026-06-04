# =====================================================================
# 1. CANDIDATE S3 STORAGE (Automation & File Targets)
# =====================================================================
# Dynamic, per-candidate private storage sandboxes
resource "aws_s3_bucket" "candidate_archive" {
  for_each      = local.candidates
  bucket        = "${each.key}-archive-bucket"
  force_destroy = true 
}

# 1. Generate a single random hex string for the current batch deployment
resource "random_id" "batch-flag" {
  byte_length = 8
}

# 2. Seeds the exact same flag into every candidate's archive bucket
resource "aws_s3_object" "flag-file" {
  for_each     = local.candidates
  bucket       = aws_s3_bucket.candidate_archive[each.key].id
  key          = "flag.txt"
  content      = "SECRET_MSG_{BATCH_${random_id.batch-flag.hex}}"
  content_type = "text/plain"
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

# Dedicated Route Table per candidate
resource "aws_route_table" "candidate_rt" {
  for_each = local.candidates
  vpc_id   = aws_vpc.shared_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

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

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # HTTP Access
  }

  ingress {
    from_port   = 443 
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # HTTPS Access
  }
  
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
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
