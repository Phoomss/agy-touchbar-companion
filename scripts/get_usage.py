import os
import json
import time
from datetime import datetime, date

history_path = os.path.expanduser("~/.gemini/antigravity-cli/history.jsonl")
meta_path = os.path.expanduser("~/.gemini/antigravity-cli/cache/conversation_metadata.json")

today_count = 0
total_prompts = 0
today_date = date.today()

if os.path.exists(history_path):
    with open(history_path, "r", encoding="utf-8", errors="ignore") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            total_prompts += 1
            try:
                item = json.loads(line)
                ts = item.get("timestamp")
                if ts:
                    ts_sec = ts / 1000.0 if ts > 1e11 else ts
                    msg_date = datetime.fromtimestamp(ts_sec).date()
                    if msg_date == today_date:
                        today_count += 1
            except:
                pass

conv_count = 0
if os.path.exists(meta_path):
    try:
        with open(meta_path, "r", encoding="utf-8", errors="ignore") as f:
            data = json.load(f)
            conv_count = len(data.get("conversations", {}))
    except:
        pass

print(f"Today: {today_count} prompts | Total: {total_prompts} prompts | Sessions: {conv_count}")
