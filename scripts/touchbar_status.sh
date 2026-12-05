#!/bin/bash
# AGY Touch Bar Companion — Live Status & Token Script
# Preserves original touchbar_status.sh interface while upgrading to real hook state + token usage.
# Works reliably even if AntigravityMenuBar.app is not running.

MODE="${1:-text}"

python3 - "$MODE" << 'PYEOF'
import glob
import json
import os
import subprocess
import sys
import time

mode = sys.argv[1] if len(sys.argv) > 1 else "text"
settings_path = os.path.expanduser("~/.gemini/antigravity-cli/settings.json")
state_path = os.path.expanduser("~/.antigravity-menubar/state.json")
config_path = os.path.expanduser("~/.antigravity-menubar/config.json")

cfg = {}
try:
    with open(config_path, "r", encoding="utf-8") as f:
        cfg = json.load(f)
except Exception:
    cfg = {}

tb_enabled = cfg.get("touchBarEnabled", True)
show_indicator = cfg.get("showStatusIndicatorOnTouchBar", True)
show_elapsed = cfg.get("showElapsedOnTouchBar", True)
show_tokens = cfg.get("showTokensOnTouchBar", True)

if not tb_enabled and mode != "--json":
    print("AGY")
    sys.exit(0)

# 1. Read configured model
model = "Default"
try:
    with open(settings_path, "r", encoding="utf-8") as f:
        m = json.load(f).get("model", "Default")
        model = (
            m.replace("Gemini ", "")
             .replace(" (Low)", "-Low")
             .replace(" (Medium)", "-Med")
             .replace(" (High)", "-High")
        )
except Exception:
    model = "Gemini"

# 2. Check if agy process is running (handles agy and auto-updated agy.*.old)
is_running = False
try:
    out = subprocess.check_output(["/bin/ps", "-axo", "comm="], text=True, stderr=subprocess.DEVNULL)
    for line in out.splitlines():
        base = os.path.basename(line.strip())
        if base == "agy" or base.startswith("agy."):
            is_running = True
            break
except Exception:
    is_running = False

status_map = {
    "idle":       ("🟢", "Ready"),
    "starting":   ("🔵", "Starting"),
    "working":    ("🟡", "Working"),
    "processing": ("🟠", "Processing"),
    "waiting":    ("🟠", "Waiting"),
    "completed":  ("🟢", "Done"),
    "error":      ("🔴", "Error"),
    "offline":    ("⚪", "Offline"),
    "unknown":    ("⚪", "Unknown"),
}

def fmt_status(st_key):
    dot, text = status_map.get(st_key, ("⚪", "Unknown"))
    return f"{dot} {text}" if show_indicator else text

def fmt_compact(secs):
    t = max(0, int(secs))
    h, m = t // 3600, (t % 3600) // 60
    if h > 0:
        return f"{h}h{m}m"
    if m > 0:
        return f"{m}m"
    return f"{t}s"

def fmt_tokens(n):
    n = int(n or 0)
    if n >= 1_000_000:
        return f"{n/1_000_000:.1f}M"
    if n >= 1_000:
        return f"{n/1_000:.1f}K"
    return str(n)

def read_latest_transcript_tokens():
    pattern = os.path.expanduser("~/.gemini/antigravity-cli/brain/*/.system_generated/logs/transcript.jsonl")
    files = glob.glob(pattern)
    if not files:
        return None
    latest = max(files, key=os.path.getmtime)
    in_tok = out_tok = cache_tok = ctx_tok = 0
    try:
        with open(latest, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                if '"input_tokens"' not in line and '"output_tokens"' not in line:
                    continue
                try:
                    d = json.loads(line)
                except Exception:
                    continue
                i = int(d.get("input_tokens") or 0)
                o = int(d.get("output_tokens") or 0)
                c = int(d.get("cache_read_tokens") or 0)
                if i or o or c:
                    in_tok += i
                    out_tok += o
                    cache_tok += c
                    ctx_tok = i + c
        return {
            "input": in_tok,
            "output": out_tok,
            "cacheRead": cache_tok,
            "total": in_tok + out_tok,
            "context": ctx_tok,
        }
    except Exception:
        return None

status = "offline" if not is_running else "idle"
source = "process"
workspace = ""
activity = "Not running" if not is_running else "Running"
elapsed = ""
last_error = ""
tokens = None

if os.path.exists(state_path):
    try:
        with open(state_path, "r", encoding="utf-8") as f:
            st = json.load(f)
        sessions = st.get("sessions") or {}
        active_id = st.get("activeConversationId")
        sess = sessions.get(active_id) if active_id in sessions else (
            max(sessions.values(), key=lambda s: s.get("updatedAt", 0)) if sessions else None
        )
        if sess and is_running:
            raw_status = sess.get("status", "idle")
            age = time.time() - float(sess.get("updatedAt", 0))
            if raw_status == "completed" and age > 45:
                status = "idle"
            else:
                status = raw_status if raw_status in status_map else "unknown"
            source = "hook"
            workspace = sess.get("workspaceName", "")
            activity = sess.get("lastActivity", "")
            last_error = sess.get("lastError", "")
            tokens = sess.get("tokens")
            start_ts = sess.get("turnStartTime") if status in ("working", "processing") else sess.get("sessionStartTime")
            if start_ts:
                elapsed = fmt_compact(time.time() - float(start_ts))
    except Exception:
        pass

if tokens is None and is_running:
    tokens = read_latest_transcript_tokens()

tok_badge = ""
if tokens and (tokens.get("context") or tokens.get("total")):
    tok_badge = f"🪙 {fmt_tokens(tokens.get('context') or tokens.get('total'))}"

if mode == "--json":
    print(json.dumps({
        "status": status,
        "display": fmt_status(status),
        "source": source,
        "running": is_running,
        "workspace": workspace,
        "model": model,
        "activity": activity,
        "elapsed": elapsed,
        "tokens": tokens,
        "lastError": last_error,
    }))
else:
    label = fmt_status(status)
    if status == "error":
        print(f"AGY | {label}")
    elif is_running:
        parts = ["AGY", label]
        if show_elapsed and elapsed:
            parts.append(f"⏱ {elapsed}")
        if show_tokens and tok_badge:
            parts.append(tok_badge)
        print(" | ".join(parts))
    else:
        print(f"AGY | {label}")
PYEOF
