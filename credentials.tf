variable "user-count" {
  default = 1
}

resource "aws_iam_group" "candidate" {
  name = "intern-candidate"
  path = "/"
}

resource "aws_iam_group_policy_attachment" "attach-policy-to-group" {
  group      = aws_iam_group.candidate.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

module "iam-users" {
  source     = "./modules/iam-user"
  user-count = var.user-count
  group-name = aws_iam_group.candidate.name
}

locals {
  merged-credentials = zipmap(tolist(module.iam-users.username), tolist(module.iam-users.password))
  csv_header         = "key,value"
  csv_rows = [
    for k, v in local.merged-credentials :
    "${k},${v}"
  ]
  csv_content = join("\n", concat([local.csv_header],local.csv_rows))
}


resource "local_file" "credentials_csv" {
  filename = "./credentials.csv"
  content  = local.csv_content
}