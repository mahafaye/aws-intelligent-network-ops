import json
import os
import boto3
import logging
import urllib.request
import urllib.error
from datetime import datetime, timedelta

logger = logging.getLogger()
logger.setLevel(logging.INFO)

cloudwatch = boto3.client('logs')
ec2 = boto3.client('ec2')

ANTHROPIC_API_KEY = os.environ.get('ANTHROPIC_API_KEY', '')
FLOW_LOG_GROUP = os.environ.get('FLOW_LOG_GROUP', '/aws/vpc/flow-logs')


def get_network_summary():
    """Get current VPC summary."""
    try:
        vpcs = ec2.describe_vpcs(Filters=[{'Name': 'state', 'Values': ['available']}])
        return {
            'vpc_count': len(vpcs['Vpcs']),
            'vpcs': [{'id': v['VpcId'], 'cidr': v['CidrBlock']} for v in vpcs['Vpcs']]
        }
    except Exception as e:
        logger.error(f"Network summary error: {e}")
        return {'error': str(e)}


def route_question(question):
    """Route question to right data source."""
    summary = get_network_summary()
    return {
        'network_summary': summary,
        'query_type': 'general',
        'timestamp': datetime.now().isoformat()
    }


def ask_claude(user_question, network_context):
    """Call Claude API."""
    system_prompt = """You are an expert AWS network security analyst with CCIE-level knowledge.
Analyze AWS network infrastructure and answer questions clearly and concisely.
When you see suspicious patterns explain them and suggest remediation steps."""

    user_message = f"""Network Context:
{json.dumps(network_context, indent=2, default=str)}

Question: {user_question}

Please analyze and answer clearly."""

    payload = {
        "model": "claude-haiku-4-5-20251001",
        "max_tokens": 1000,
        "system": system_prompt,
        "messages": [{"role": "user", "content": user_message}]
    }

    logger.info(f"Calling Anthropic API with model: {payload['model']}")

    req = urllib.request.Request(
        "https://api.anthropic.com/v1/messages",
        data=json.dumps(payload).encode(),
        headers={
            "Content-Type": "application/json",
            "x-api-key": ANTHROPIC_API_KEY,
            "anthropic-version": "2023-06-01"
        },
        method="POST"
    )

    try:
        with urllib.request.urlopen(req) as response:
            result = json.loads(response.read())
            return result['content'][0]['text']
    except urllib.error.HTTPError as e:
        error_body = e.read().decode()
        logger.error(f"Anthropic API error {e.code}: {error_body}")
        raise Exception(f"Anthropic API error {e.code}: {error_body}")


def lambda_handler(event, context):
    logger.info(f"Chatbot query: {json.dumps(event)}")
    try:
        body = json.loads(event.get('body', '{}'))
        question = body.get('question', 'Give me a network security summary')
        logger.info(f"Question: {question}")

        network_context = route_question(question)
        answer = ask_claude(question, network_context)

        return {
            'statusCode': 200,
            'headers': {
                'Content-Type': 'application/json',
                'Access-Control-Allow-Origin': '*'
            },
            'body': json.dumps({
                'question': question,
                'answer': answer,
                'timestamp': datetime.now().isoformat()
            })
        }
    except Exception as e:
        logger.error(f"Chatbot error: {e}")
        return {
            'statusCode': 500,
            'body': json.dumps({'error': str(e)})
        }
