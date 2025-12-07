#!/bin/bash

# Get WiFi device name
WIFI_DEVICE=$(nmcli -t -f DEVICE,TYPE device status | grep -E ':wifi$' | cut -d: -f1 | head -1)

if [ -z "$WIFI_DEVICE" ]; then
    echo '{"text": "󰤭", "tooltip": "No WiFi device found", "class": "disabled"}'
    exit 0
fi

# Check if WiFi is enabled
WIFI_STATE=$(nmcli -t -f DEVICE,STATE device status | grep "^${WIFI_DEVICE}:" | cut -d: -f2)

if [ "$WIFI_STATE" != "connected" ] && [ "$WIFI_STATE" != "disconnected" ]; then
    echo "{\"text\": \"󰤭\", \"tooltip\": \"WiFi is ${WIFI_STATE}\", \"class\": \"disabled\"}"
    exit 0
fi

# Get connection status
CONNECTION=$(nmcli -t -f DEVICE,NAME,SSID device status | grep "^${WIFI_DEVICE}:" | cut -d: -f3)

if [ -z "$CONNECTION" ] || [ "$CONNECTION" = "--" ]; then
    # Not connected
    SIGNAL=$(nmcli -t -f SSID,SIGNAL device wifi list | head -1 | cut -d: -f2)
    echo "{\"text\": \"󰤯\", \"tooltip\": \"WiFi disconnected\\nClick to connect\", \"class\": \"disconnected\"}"
else
    # Connected - get signal strength
    SIGNAL=$(nmcli -t -f DEVICE,SIGNAL device wifi | grep "^${WIFI_DEVICE}:" | cut -d: -f2)
    if [ -z "$SIGNAL" ]; then
        SIGNAL="0"
    fi
    
    # Choose icon based on signal strength
    if [ "$SIGNAL" -gt 75 ]; then
        ICON="󰤨"
    elif [ "$SIGNAL" -gt 50 ]; then
        ICON="󰤥"
    elif [ "$SIGNAL" -gt 25 ]; then
        ICON="󰤢"
    else
        ICON="󰤟"
    fi
    
    # Truncate long SSID names
    SSID_DISPLAY="$CONNECTION"
    if [ ${#SSID_DISPLAY} -gt 20 ]; then
        SSID_DISPLAY="${SSID_DISPLAY:0:17}..."
    fi
    
    echo "{\"text\": \"${ICON} ${SSID_DISPLAY}\", \"tooltip\": \"Connected: ${CONNECTION}\\nSignal: ${SIGNAL}%\\nClick to disconnect or right-click for menu\", \"class\": \"connected\"}"
fi

