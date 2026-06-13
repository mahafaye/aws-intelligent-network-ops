terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "s3" {
  source       = "./modules/s3"
  project_name = var.project_name
  account_id   = var.account_id
}

module "sns" {
  source        = "./modules/sns"
  project_name  = var.project_name
  alert_email   = var.alert_email
}

module "firewall" {
  source       = "./modules/firewall"
  project_name = var.project_name
  vpc_id       = var.vpc_id
  subnet_ids   = var.subnet_ids
}

module "lambda" {
  source               = "./modules/lambda"
  project_name         = var.project_name
  flow_logs_bucket_arn = module.s3.bucket_arn
  flow_logs_bucket_id  = module.s3.bucket_id
  sns_topic_arn        = module.sns.topic_arn
  firewall_policy_arn  = module.firewall.firewall_policy_arn
  flow_log_group_name  = module.s3.flow_log_group_name
  anthropic_api_key    = var.anthropic_api_key
  aws_region           = var.aws_region
}
