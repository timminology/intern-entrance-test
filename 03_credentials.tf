resource "aws_iam_group" "candidate" {
  name = "intern-candidate"
  path = "/"
}

resource "aws_iam_group_policy_attachment" "ec2-access" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
}

resource "aws_iam_group_policy_attachment" "iam-access" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/IAMFullAccess"
}

resource "aws_iam_group_policy_attachment" "ssm-access" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMFullAccess"
}

resource "aws_iam_group_policy_attachment" "s3-access" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

resource "aws_iam_group_policy_attachment" "cloudshell-access" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/AWSCloudShellFullAccess"
}

module "iam-users" {
  source     = "./modules/iam-user"
  candidate = var.candidate_names
  group-name = aws_iam_group.candidate.name
}

locals {
  csv_header = "username,password"
  csv_rows = [
    for username, password in module.iam-users.password :
    "${username},${password}"
  ]
  csv_content = join("\n", concat([local.csv_header], local.csv_rows))
}


resource "local_file" "credentials_csv" {
  filename = "./credentials.csv"
  content  = local.csv_content
}