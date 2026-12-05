#!/bin/bash
MODEL="$1"
SETTINGS_FILE="$HOME/.gemini/antigravity-cli/settings.json"

if [ -z "$MODEL" ]; then
    echo "Usage: $0 <model_name>"
    exit 1
fi

python3 -c "
import json
import os

path = os.path.expanduser('$SETTINGS_FILE')
try:
    if os.path.exists(path):
        with open(path, 'r') as f:
            data = json.load(f)
    else:
        data = {}
    data['model'] = '$MODEL'
    with open(path, 'w') as f:
        json.dump(data, f, indent=2)
    print('Updated model to $MODEL')
except Exception as e:
    print('Error:', e)
"
