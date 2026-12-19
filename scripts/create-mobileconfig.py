#!/usr/bin/env python3
import argparse, base64, json, plistlib, subprocess, tempfile, uuid
from pathlib import Path

parser = argparse.ArgumentParser(description='Create a DYNext signed mobileconfig license profile')
parser.add_argument('private_key', help='Offline RSA private key PEM; never commit this file')
parser.add_argument('license_json', help='License payload JSON')
parser.add_argument('output', help='Output .mobileconfig path')
args = parser.parse_args()

payload = json.loads(Path(args.license_json).read_text(encoding='utf-8'))
if payload.get('product') != 'DYNext' or not isinstance(payload.get('license_id'), str):
    raise SystemExit('Payload must contain product=DYNext and a string license_id')
canonical = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode('utf-8')
with tempfile.NamedTemporaryFile() as payload_file, tempfile.NamedTemporaryFile() as signature_file:
    payload_file.write(canonical); payload_file.flush()
    subprocess.run(['openssl', 'dgst', '-sha256', '-sign', args.private_key, '-out', signature_file.name, payload_file.name], check=True)
    signature_file.seek(0)
    signature = base64.b64encode(signature_file.read()).decode('ascii')

profile = {
    'PayloadType': 'Configuration',
    'PayloadVersion': 1,
    'PayloadIdentifier': 'com.luotong.dynext.license.profile',
    'PayloadUUID': str(uuid.uuid4()).upper(),
    'PayloadDisplayName': 'DYNext 本地授权',
    'PayloadDescription': 'DYNext 离线签名许可证载体；由 DYNext 设置页读取，不安装设备管理配置。',
    'PayloadOrganization': 'DYNext',
    'PayloadContent': [{
        'PayloadType': 'com.luotong.dynext.license',
        'PayloadVersion': 1,
        'PayloadIdentifier': 'com.luotong.dynext.license',
        'PayloadUUID': str(uuid.uuid4()).upper(),
        'PayloadDisplayName': 'DYNext License',
        'DYNextLicense': payload,
        'DYNextSignature': signature,
    }],
}
Path(args.output).write_bytes(plistlib.dumps(profile, fmt=plistlib.FMT_XML, sort_keys=True))
print(f'Created {args.output}')
