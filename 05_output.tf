# =====================================================================
# 5. ENVIRONMENT OUTPUT DATA
# =====================================================================
output "current_batch_secret_flag" {
  description = "The single unified flag content seeded into all candidate buckets for this batch."
  value       = "SECRET_MSG_{BATCH_${random_id.batch-flag.hex}}"
}