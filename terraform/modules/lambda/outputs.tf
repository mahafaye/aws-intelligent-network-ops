output "anomaly_function_name" { value = aws_lambda_function.anomaly_detection.function_name }
output "chatbot_function_name" { value = aws_lambda_function.chatbot.function_name }
output "chatbot_api_url" { value = "${aws_apigatewayv2_stage.chatbot.invoke_url}/ask" }
