output "password" {
  value = tolist(aws_iam_user_login_profile.candidate-profile.*.password)
}

output "username" {
  value = tolist(aws_iam_user.candidate-user.*.name)
}