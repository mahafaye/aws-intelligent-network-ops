output "flow_logs_bucket" {
  description = "S3 bucket for VPC flow logs"
  value       = module.s3.bucket_id
}

output "sns_topic_arn" {
  description = "SNS topic for anomaly alerts"
  value       = module.sns.topic_arn
}

output "anomaly_detection_function" {
  description = "Anomaly detection Lambda function name"
  value       = module.lambda.anomaly_function_name
}

output "chatbot_function" {
  description = "Network chatbot Lambda function name"
  value       = module.lambda.chatbot_function_name
}

output "chatbot_api_url" {
  description = "API Gateway URL for network chatbot"
  value       = module.lambda.chatbot_api_url
}

output "firewall_arn" {
  description = "Network Firewall ARN"
  value       = module.firewall.firewall_arn
}
