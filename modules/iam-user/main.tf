resource "aws_iam_user" "candidate-user" {
  count = var.user-count
  name = "candidate-${count.index+1}"
  path = "/"
  force_destroy = true
}

resource "aws_iam_user_login_profile" "candidate-profile" {
  count = var.user-count
  user    = aws_iam_user.candidate-user[count.index].name
  password_length = 10
}

resource "aws_iam_user_group_membership" "add-to-group" {
  count = var.user-count
  user = aws_iam_user.candidate-user[count.index].name

  groups = [
    var.group-name
  ]
}