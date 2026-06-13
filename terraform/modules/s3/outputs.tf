output "bucket_id" { value = aws_s3_bucket.flow_logs.id }
output "bucket_arn" { value = aws_s3_bucket.flow_logs.arn }
output "flow_log_group_name" { value = aws_cloudwatch_log_group.flow_logs.name }
