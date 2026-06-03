# Variable populated by your terraform.tfvars file
variable "candidate_names" {
  type        = list(string)
  description = "List of unique candidate prefixes"
}