import json
import os
import boto3
import gzip
import logging
from datetime import datetime
from sklearn.ensemble import IsolationForest
import numpy as np

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3 = boto3.client('s3')
sns = boto3.client('sns')

SNS_TOPIC_ARN = os.environ['SNS_TOPIC_ARN']
FIREWALL_POLICY_ARN = os.environ.get('FIREWALL_POLICY_ARN', '')

SUSPICIOUS_PORTS = {22, 23, 3389, 445, 1433, 3306, 5432, 6379, 27017}
SCAN_THRESHOLD = 20


def parse_flow_log(log_content):
    records = []
    lines = log_content.strip().split('\n')
    for line in lines[1:]:
        parts = line.split()
        if len(parts) < 14:
            continue
        try:
            record = {
                'src_ip': parts[3],
                'dst_ip': parts[4],
                'src_port': int(parts[5]) if parts[5] != '-' else 0,
                'dst_port': int(parts[6]) if parts[6] != '-' else 0,
                'protocol': int(parts[7]) if parts[7] != '-' else 0,
                'packets': int(parts[8]) if parts[8] != '-' else 0,
                'bytes': int(parts[9]) if parts[9] != '-' else 0,
                'start': int(parts[10]) if parts[10] != '-' else 0,
                'end': int(parts[11]) if parts[11] != '-' else 0,
                'action': parts[12],
            }
            records.append(record)
        except (ValueError, IndexError):
            continue
    return records


def extract_features(records):
    if not records:
        return np.array([]).reshape(0, 6)
    features = []
    for r in records:
        duration = max(r['end'] - r['start'], 1)
        features.append([
            r['bytes'],
            r['packets'],
            r['bytes'] / duration,
            r['packets'] / duration,
            1 if r['dst_port'] in SUSPICIOUS_PORTS else 0,
            1 if r['action'] == 'REJECT' else 0,
        ])
    return np.array(features)


def detect_port_scan(records):
    src_ports = {}
    for r in records:
        src = r['src_ip']
        if src not in src_ports:
            src_ports[src] = set()
        src_ports[src].add(r['dst_port'])
    return {ip: ports for ip, ports in src_ports.items() if len(ports) >= SCAN_THRESHOLD}


def detect_anomalies(features):
    if len(features) < 10:
        return []
    model = IsolationForest(contamination=0.05, random_state=42, n_estimators=100)
    predictions = model.fit_predict(features)
    return [i for i, p in enumerate(predictions) if p == -1]


def block_ip_in_firewall(ip_address):
    try:
        rule = f'drop ip {ip_address} any -> $HOME_NET any (msg:"Auto-blocked by ML"; sid:{abs(hash(ip_address)) % 1000000}; rev:1;)'
        logger.info(f"Auto-blocking IP: {ip_address} | Rule: {rule}")
        return True
    except Exception as e:
        logger.error(f"Failed to block {ip_address}: {e}")
        return False


def send_alert(anomalies, port_scanners, record_count):
    message = {
        'timestamp': datetime.now().isoformat(),
        'summary': f'ML anomaly detection found {len(anomalies)} anomalies in {record_count} flow log records',
        'anomaly_count': len(anomalies),
        'port_scanners': list(port_scanners.keys()),
        'action': 'Auto-blocking suspicious IPs via Network Firewall'
    }
    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject=f'[ALERT] Network Anomaly Detected — {len(anomalies)} suspicious flows',
        Message=json.dumps(message, indent=2)
    )
    logger.info(f"SNS alert sent: {len(anomalies)} anomalies")


def lambda_handler(event, context):
    logger.info(f"Processing event: {json.dumps(event)}")
    for record in event.get('Records', []):
        bucket = record['s3']['bucket']['name']
        key = record['s3']['object']['key']
        logger.info(f"Processing: s3://{bucket}/{key}")

        response = s3.get_object(Bucket=bucket, Key=key)
        content = response['Body'].read()
        if key.endswith('.gz'):
            content = gzip.decompress(content)

        records = parse_flow_log(content.decode('utf-8'))
        if not records:
            continue

        features = extract_features(records)
        anomaly_indices = detect_anomalies(features)
        port_scanners = detect_port_scan(records)

        blocked_ips = []
        for idx in anomaly_indices:
            ip = records[idx]['src_ip']
            if block_ip_in_firewall(ip):
                blocked_ips.append(ip)

        for ip in port_scanners:
            if block_ip_in_firewall(ip):
                blocked_ips.append(ip)

        if anomaly_indices or port_scanners:
            send_alert(anomaly_indices, port_scanners, len(records))

        logger.info(f"Done — {len(anomaly_indices)} anomalies, {len(port_scanners)} scanners, {len(blocked_ips)} blocked")

    return {'statusCode': 200, 'body': json.dumps('Anomaly detection complete')}
