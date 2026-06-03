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