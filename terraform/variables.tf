variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name for tagging"
  type        = string
  default     = "intelligent-network-ops"
}

variable "account_id" {
  description = "AWS Account ID"
  type        = string
  default     = ""
}

variable "alert_email" {
  description = "Email address for anomaly alerts"
  type        = string
  default     = "mohamed@dordorllc.com"
}

variable "vpc_id" {
  description = "VPC ID to monitor"
  type        = string
  default     = ""
}

variable "subnet_ids" {
  description = "Subnet IDs for Network Firewall"
  type        = list(string)
  default     = []
}

variable "anthropic_api_key" {
  description = "Anthropic API key for network chatbot"
  type        = string
  sensitive   = true
  default     = ""
}
