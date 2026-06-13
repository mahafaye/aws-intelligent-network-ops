# ── IAM Role for Lambda ───────────────────────────────────────────────────────
resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-lambda-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "lambda_policy" {
  name = "${var.project_name}-lambda-policy"
  role = aws_iam_role.lambda_role.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents", "logs:StartQuery", "logs:GetQueryResults"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:ListBucket"]
        Resource = [var.flow_logs_bucket_arn, "${var.flow_logs_bucket_arn}/*"]
      },
      {
        Effect = "Allow"
        Action = ["sns:Publish"]
        Resource = var.sns_topic_arn
      },
      {
        Effect = "Allow"
        Action = ["network-firewall:UpdateRuleGroup", "network-firewall:DescribeRuleGroup"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = ["ec2:DescribeVpcs", "ec2:DescribeSubnets", "ec2:DescribeSecurityGroups"]
        Resource = "*"
      }
    ]
  })
}

# ── Anomaly Detection Lambda ──────────────────────────────────────────────────
data "archive_file" "anomaly_detection" {
  type        = "zip"
  source_dir  = "${path.module}/../../../lambda/anomaly_detection"
  output_path = "${path.module}/anomaly_detection.zip"
}

resource "aws_lambda_function" "anomaly_detection" {
  filename         = data.archive_file.anomaly_detection.output_path
  function_name    = "${var.project_name}-anomaly-detection"
  role             = aws_iam_role.lambda_role.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 300
  memory_size      = 512
  source_code_hash = data.archive_file.anomaly_detection.output_base64sha256

  environment {
    variables = {
      SNS_TOPIC_ARN       = var.sns_topic_arn
      FIREWALL_POLICY_ARN = var.firewall_policy_arn
    }
  }

  layers = [aws_lambda_layer_version.sklearn.arn]
  tags   = { Name = "${var.project_name}-anomaly-detection" }
}

# ── Lambda Layer for scikit-learn ─────────────────────────────────────────────
resource "aws_lambda_layer_version" "sklearn" {
  layer_name          = "${var.project_name}-sklearn-layer"
  compatible_runtimes = ["python3.11"]
  filename            = "${path.module}/sklearn_layer.zip"
  lifecycle {
    ignore_changes = [filename]
  }
}

# ── S3 trigger for anomaly detection ─────────────────────────────────────────
resource "aws_s3_bucket_notification" "flow_logs_trigger" {
  bucket = var.flow_logs_bucket_id
  lambda_function {
    lambda_function_arn = aws_lambda_function.anomaly_detection.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "AWSLogs/"
    filter_suffix       = ".log.gz"
  }
  depends_on = [aws_lambda_permission.s3_invoke]
}

resource "aws_lambda_permission" "s3_invoke" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.anomaly_detection.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = var.flow_logs_bucket_arn
}

# ── Chatbot Lambda ────────────────────────────────────────────────────────────
data "archive_file" "chatbot" {
  type        = "zip"
  source_dir  = "${path.module}/../../../lambda/chatbot"
  output_path = "${path.module}/chatbot.zip"
}

resource "aws_lambda_function" "chatbot" {
  filename         = data.archive_file.chatbot.output_path
  function_name    = "${var.project_name}-chatbot"
  role             = aws_iam_role.lambda_role.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 60
  memory_size      = 256
  source_code_hash = data.archive_file.chatbot.output_base64sha256

  environment {
    variables = {
      ANTHROPIC_API_KEY  = var.anthropic_api_key
      FLOW_LOG_GROUP     = var.flow_log_group_name
    }
  }

  tags = { Name = "${var.project_name}-chatbot" }
}

# ── API Gateway for Chatbot ───────────────────────────────────────────────────
resource "aws_apigatewayv2_api" "chatbot" {
  name          = "${var.project_name}-chatbot-api"
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["POST", "OPTIONS"]
    allow_headers = ["Content-Type"]
  }
  tags = { Name = "${var.project_name}-chatbot-api" }
}

resource "aws_apigatewayv2_integration" "chatbot" {
  api_id             = aws_apigatewayv2_api.chatbot.id
  integration_type   = "AWS_PROXY"
  integration_uri    = aws_lambda_function.chatbot.invoke_arn
  integration_method = "POST"
}

resource "aws_apigatewayv2_route" "chatbot" {
  api_id    = aws_apigatewayv2_api.chatbot.id
  route_key = "POST /ask"
  target    = "integrations/${aws_apigatewayv2_integration.chatbot.id}"
}

resource "aws_apigatewayv2_stage" "chatbot" {
  api_id      = aws_apigatewayv2_api.chatbot.id
  name        = "$default"
  auto_deploy = true
  tags        = { Name = "${var.project_name}-chatbot-stage" }
}

resource "aws_lambda_permission" "api_gateway_invoke" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.chatbot.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.chatbot.execution_arn}/*/*"
}

# ── CloudWatch Alarms ─────────────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "anomaly_errors" {
  alarm_name          = "${var.project_name}-anomaly-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  alarm_description   = "Anomaly detection Lambda errors"
  dimensions = {
    FunctionName = aws_lambda_function.anomaly_detection.function_name
  }
  tags = { Name = "${var.project_name}-anomaly-errors" }
}
