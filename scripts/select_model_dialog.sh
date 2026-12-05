#!/bin/bash
CHOICE=$(osascript << 'APPLESCRIPT'
set modelList to {"Gemini 3.7 Flash (Low)", "Gemini 3.7 Flash (Medium)", "Gemini 3.7 Flash (High)", "Gemini 3.7 Flash", "Gemini 3.5 Pro", "Gemini 3.5 Flash"}
set chosen to choose from list modelList with title "Antigravity Model Selection" with prompt "เลือก Model ที่ต้องการใช้งานสำหรับ Antigravity:" default items {"Gemini 3.7 Flash (Low)"}
if chosen is not false then
    return item 1 of chosen
else
    return ""
end if
APPLESCRIPT
)

if [ -n "$CHOICE" ]; then
    ~/.antigravity-menubar/set_model.sh "$CHOICE"
fi
