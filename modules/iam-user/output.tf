output "password" {
  value = { for k, v in aws_iam_user_login_profile.candidate-profile : k => v.password }
  description = "A map of candidate usernames to their generated passwords"
}

output "username" {
  value = [ for k, v in aws_iam_user.candidate-user : v.name ]
  description = "A list of created candidate usernames"
}