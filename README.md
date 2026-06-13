# AWS Intelligent Network Ops

AI-powered network operations platform that automatically ingests VPC Flow Logs, detects anomalies using ML, auto-blocks threats via AWS Network Firewall, and answers network security questions in plain English through a Claude-powered chatbot.

## Architecture

```
VPC Flow Logs (Production + Dev + Shared)
              │
              ▼
         S3 Bucket
    (flow logs ingestion)
              │
         S3 trigger
              │
              ▼
    Lambda — ML Anomaly Detection
    (Isolation Forest algorithm)
         │              │
         ▼              ▼
AWS Network Firewall   SNS Alerts
  (auto-block IPs)  (Email notifications)

         ──────────────────
              AI Layer
         ──────────────────

    Network Chatbot (Claude API)
    ┌─────────────────────────────┐
    │ "Show blocked traffic"      │
    │ "Any port scans today?"     │
    │ "Top bandwidth consumers?"  │
    └─────────────────────────────┘
              │
              ▼
    API Gateway → Lambda → CloudWatch Logs
```

## Features

### ML Anomaly Detection
- Ingests VPC Flow Logs automatically via S3 trigger
- Isolation Forest algorithm detects unusual traffic patterns
- Port scan detection — flags IPs hitting 20+ ports in 10 seconds
- SSH brute force detection
- Auto-blocks malicious IPs in AWS Network Firewall
- SNS email alerts with full anomaly report

### Network Chatbot
- Ask questions in plain English
- "Show me all blocked traffic in the last hour"
- "Are there any port scans today?"
- "What are the top bandwidth consumers?"
- "Give me a network security summary"
- Powered by Claude API with CCIE-level networking context

### Infrastructure
- Serverless — Lambda + API Gateway, zero idle cost
- Network Firewall with ML-generated block rules
- CloudWatch Logs integration
- Full Terraform IaC
- GitHub Actions CI/CD — tests Python and validates Terraform

## Usage

```bash
# Deploy infrastructure
cd terraform
terraform init
terraform plan
terraform apply

# Query the chatbot
curl -X POST https://YOUR_API_URL/ask \
  -H "Content-Type: application/json" \
  -d '{"question": "Show me blocked traffic in the last hour"}'

# Destroy when done
terraform destroy
```

## Real World Impact
Built to solve a real operational problem — manually analyzing VPC Flow Logs used to take hours. This platform reduces that to zero — anomalies are detected and blocked automatically, with plain English summaries available on demand.

## Prerequisites
- Terraform >= 1.0
- AWS CLI configured
- Python 3.11
- Anthropic API key (for chatbot)

## Cost
~$5-10/month running cost (Lambda + API Gateway + S3). Scales to zero when no traffic.
