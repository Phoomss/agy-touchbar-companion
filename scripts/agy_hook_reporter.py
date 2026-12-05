#!/usr/bin/env python3
"""
AGY Touch Bar Companion — Native Antigravity Lifecycle Hook Reporter.
Reads hook JSON payload from stdin, atomically updates ~/.antigravity-menubar/state.json,
and always emits {} to stdout so Antigravity execution is never blocked or altered.
"""

import json
import os
import sys
import tempfile
import time

BASE_DIR = os.path.expanduser("~/.antigravity-menubar")
STATE_PATH = os.path.join(BASE_DIR, "state.json")
CONFIG_PATH = os.path.join(BASE_DIR, "config.json")
DEBUG_LOG = os.path.join(BASE_DIR, "debug.log")
MAX_SESSIONS = 20
MAX_ACTIVITY_EVENTS = 60


def append_activity(state, event_type, title, detail, ws_name, conv_id, now):
    events = state.setdefault("recentActivity", [])
    if not isinstance(events, list):
        events = []
        state["recentActivity"] = events
    # Avoid flooding the feed with repeated processing ticks for the same conversation within 20s
    if events:
        last = events[0]
        if (
            last.get("type") == event_type
            and last.get("conversationId") == conv_id
            and event_type == "processing"
            and (now - float(last.get("timestamp", 0))) < 20.0
        ):
            last["detail"] = detail
            last["timestamp"] = now
            return
    events.insert(0, {
        "id": f"{int(now * 1000)}-{event_type}",
        "timestamp": now,
        "type": event_type,
        "title": title,
        "detail": detail,
        "workspaceName": ws_name,
        "conversationId": conv_id,
    })
    if len(events) > MAX_ACTIVITY_EVENTS:
        del events[MAX_ACTIVITY_EVENTS:]


def load_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def debug_log(msg):
    cfg = load_json(CONFIG_PATH, {})
    if not cfg.get("debugLogging", False):
        return
    try:
        ts = time.strftime("%Y-%m-%d %H:%M:%S")
        with open(DEBUG_LOG, "a", encoding="utf-8") as f:
            f.write(f"[{ts}] [hook] {msg}\n")
    except Exception:
        pass


def derive_workspace(payload):
    cwd = payload.get("cwd") or ""
    ws_paths = payload.get("workspacePaths") or []
    path = cwd if cwd else (ws_paths[0] if ws_paths else "")
    if not path:
        return "", ""
    norm = os.path.normpath(path)
    home = os.path.normpath(os.path.expanduser("~"))
    name = "~" if norm == home else os.path.basename(norm)
    return norm, name


def parse_transcript_tokens(transcript_path, conv_id):
    candidates = []
    if transcript_path:
        candidates.append(transcript_path)
    if conv_id and conv_id != "default":
        candidates.append(
            os.path.expanduser(
                f"~/.gemini/antigravity-cli/brain/{conv_id}/.system_generated/logs/transcript.jsonl"
            )
        )
    path = next((p for p in candidates if p and os.path.exists(p)), None)
    if not path:
        return None
    in_tok = 0
    out_tok = 0
    cache_tok = 0
    ctx_tok = 0
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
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


def main():
    try:
        raw = sys.stdin.read()
        if not raw.strip():
            print("{}")
            return
        payload = json.loads(raw)
    except Exception as e:
        debug_log(f"Failed to parse stdin: {e}")
        print("{}")
        return

    try:
        os.makedirs(BASE_DIR, exist_ok=True)
        now = time.time()
        event = payload.get("hookEventName", "")
        conv_id = payload.get("conversationId") or "default"
        model_name = payload.get("modelName") or ""
        ws_path, ws_name = derive_workspace(payload)

        state = load_json(STATE_PATH, {
            "schemaVersion": 1,
            "activeConversationId": conv_id,
            "sessions": {},
            "updatedAt": now,
        })
        if not isinstance(state, dict):
            state = {"schemaVersion": 1, "activeConversationId": conv_id, "sessions": {}, "updatedAt": now}
        sessions = state.setdefault("sessions", {})

        session = sessions.get(conv_id, {
            "conversationId": conv_id,
            "sessionStartTime": now,
            "turnStartTime": now,
            "status": "ready",
            "statusSource": "hook",
            "workspacePath": ws_path,
            "workspaceName": ws_name,
            "modelName": model_name,
            "lastActivity": "Initialized",
            "lastTool": "",
            "lastError": "",
            "lastCompletedAt": None,
            "lastCompletedSummary": "",
            "updatedAt": now,
        })

        if ws_path:
            session["workspacePath"] = ws_path
            session["workspaceName"] = ws_name
        if model_name:
            session["modelName"] = model_name

        prev_status = session.get("status", "unknown")

        if event == "SessionStart":
            session["sessionStartTime"] = now
            session["turnStartTime"] = now
            session["status"] = "idle"
            session["lastActivity"] = "Session started"
            session["lastError"] = ""
            append_activity(state, "started", "AGY Started", f"Session ready in {ws_name}" if ws_name else "Session ready", ws_name, conv_id, now)
        elif event == "PreInvocation":
            if prev_status in ("idle", "completed", "error", "offline", "unknown"):
                session["turnStartTime"] = now
                append_activity(state, "processing", "Task Processing", f"Working in {ws_name}" if ws_name else "Working on task", ws_name, conv_id, now)
            session["status"] = "working"
            inv_num = payload.get("invocationNum")
            session["lastActivity"] = f"Thinking (step {inv_num})" if inv_num else "Thinking"
        elif event == "PostToolUse":
            tool_call = payload.get("toolCall") or {}
            tool_name = tool_call.get("name") or "tool"
            tool_err = (payload.get("error") or "").strip()
            session["lastTool"] = tool_name
            if tool_err:
                session["status"] = "processing"
                session["lastError"] = tool_err[:240]
                session["lastActivity"] = f"Tool error: {tool_name}"
                append_activity(state, "error", "Error Detected", f"{tool_name}: {tool_err[:120]}", ws_name, conv_id, now)
            elif tool_name == "ask_question":
                session["status"] = "waiting"
                session["lastActivity"] = "Waiting for user answer"
                append_activity(state, "waiting", "Waiting for Input", "Antigravity asked a question", ws_name, conv_id, now)
            else:
                session["status"] = "processing"
                session["lastActivity"] = f"Ran {tool_name}"
                append_activity(state, "processing", "Task Processing", f"Used {tool_name}", ws_name, conv_id, now)
        elif event == "PostInvocation":
            if session.get("status") != "waiting":
                session["status"] = "working"
                session["lastActivity"] = "Processing response"
        elif event == "Stop":
            reason = payload.get("terminationReason") or ""
            stop_err = (payload.get("error") or "").strip()
            fully_idle = payload.get("fullyIdle", True)
            if reason == "ERROR" or stop_err:
                session["status"] = "error"
                session["lastError"] = (stop_err or reason or "Execution error")[:240]
                session["lastActivity"] = "Task failed"
                append_activity(state, "error", "Error Detected", (stop_err or reason or "Execution error")[:120], ws_name, conv_id, now)
            elif reason == "USER_CANCELED":
                session["status"] = "idle"
                session["lastActivity"] = "Canceled by user"
                append_activity(state, "idle", "Task Canceled", "Stopped by user", ws_name, conv_id, now)
            elif reason == "NO_TOOL_CALL" and fully_idle:
                session["status"] = "completed"
                session["lastCompletedAt"] = now
                last_tool = session.get("lastTool")
                session["lastCompletedSummary"] = f"Completed ({last_tool})" if last_tool else "Task completed"
                session["lastActivity"] = "Task completed"
                session["lastError"] = ""
                append_activity(state, "completed", "Task Completed", f"Finished in {ws_name}" if ws_name else "Task finished", ws_name, conv_id, now)
            else:
                session["status"] = "idle"
                session["lastActivity"] = f"Stopped ({reason})" if reason else "Ready"
        else:
            session["lastActivity"] = f"Event: {event}" if event else session.get("lastActivity", "Active")

        session["statusSource"] = "hook"
        session["updatedAt"] = now
        tok = parse_transcript_tokens(payload.get("transcriptPath"), conv_id)
        if tok is not None:
            session["tokens"] = tok
        sessions[conv_id] = session

        # Prune oldest sessions to keep state file small
        if len(sessions) > MAX_SESSIONS:
            sorted_ids = sorted(sessions.keys(), key=lambda k: sessions[k].get("updatedAt", 0), reverse=True)
            state["sessions"] = {k: sessions[k] for k in sorted_ids[:MAX_SESSIONS]}

        state["activeConversationId"] = conv_id
        state["updatedAt"] = now

        # Atomic write with 0600 permissions
        fd, tmp_path = tempfile.mkstemp(prefix=".state.", suffix=".tmp", dir=BASE_DIR)
        try:
            os.fchmod(fd, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(state, f, indent=2)
            os.replace(tmp_path, STATE_PATH)
        except Exception:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
            raise

        debug_log(f"event={event} conv={conv_id[:8]} status={session['status']} ws={ws_name}")
    except Exception as e:
        debug_log(f"Error updating state: {e}")

    print("{}")


if __name__ == "__main__":
    main()
