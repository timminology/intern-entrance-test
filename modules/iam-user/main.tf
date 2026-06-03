locals {
  candidates = toset(var.candidate)
}

resource "aws_iam_user" "candidate-user" {
  for_each = local.candidates
  name = "${each.key}"
  path = "/"
  force_destroy = true
}

resource "aws_iam_user_login_profile" "candidate-profile" {
  for_each = local.candidates
  user    = aws_iam_user.candidate-user[each.key].name
  password_length = 10
}

resource "aws_iam_user_group_membership" "add-to-group" {
  for_each = local.candidates
  user = aws_iam_user.candidate-user[each.key].name

  groups = [
    var.group-name
  ]
}