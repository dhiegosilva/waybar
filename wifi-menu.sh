#!/bin/bash

# Get WiFi device name
WIFI_DEVICE=$(nmcli -t -f DEVICE,TYPE device status | grep -E ':wifi$' | cut -d: -f1 | head -1)

if [ -z "$WIFI_DEVICE" ]; then
    exit 1
fi

# Check current connection
CURRENT_CONNECTION=$(nmcli -t -f DEVICE,CONNECTION device status | grep "^${WIFI_DEVICE}:" | cut -d: -f2)
CURRENT_SSID=""

# Get current SSID from active connection
if [ -n "$CURRENT_CONNECTION" ] && [ "$CURRENT_CONNECTION" != "--" ]; then
    # Try to get SSID from connection name or device wifi
    CURRENT_SSID=$(nmcli -t -f NAME,802-11-wireless.ssid connection show "$CURRENT_CONNECTION" 2>/dev/null | cut -d: -f2)
    if [ -z "$CURRENT_SSID" ] || [ "$CURRENT_SSID" = "--" ]; then
        # Fallback: check device wifi for connected network
        CURRENT_SSID=$(nmcli -t -f SSID,IN-USE device wifi list | grep ':\\*$' | cut -d: -f1 | head -1)
    fi
fi

# Create menu with wmenu or fuzzel
if command -v wmenu &> /dev/null; then
    MENU_CMD="wmenu"
elif command -v fuzzel &> /dev/null; then
    MENU_CMD="fuzzel"
else
    exit 1
fi

# Build menu options
MENU_OPTIONS=""
MENU_OPTIONS+="Refresh Networks\n"

# If connected, add disconnect option
if [ -n "$CURRENT_CONNECTION" ] && [ "$CURRENT_CONNECTION" != "--" ]; then
    if [ -n "$CURRENT_SSID" ]; then
        MENU_OPTIONS+="Disconnect from ${CURRENT_SSID}\n"
    else
        MENU_OPTIONS+="Disconnect\n"
    fi
fi

MENU_OPTIONS+="---\n"

# Get available networks with frequency
NETWORKS=$(nmcli -t -f SSID,SIGNAL,SECURITY,IN-USE,FREQ device wifi list | grep -v '^--:' | sort -t: -k2 -rn)

# Add networks to menu
while IFS=: read -r SSID SIGNAL SECURITY INUSE FREQ; do
    if [ -z "$SSID" ] || [ "$SSID" = "--" ]; then
        continue
    fi
    
    # Determine frequency band (5 GHz if > 5000 MHz, 2.4 GHz otherwise)
    BAND=""
    if [ -n "$FREQ" ] && [ "$FREQ" != "--" ]; then
        # Extract numeric frequency (remove "MHz" if present)
        FREQ_NUM=$(echo "$FREQ" | sed 's/ MHz//' | awk '{print $1}')
        if [ -n "$FREQ_NUM" ] && [ "$FREQ_NUM" != "--" ]; then
            if [ "$FREQ_NUM" -gt 5000 ] 2>/dev/null; then
                BAND="5GHz"
            else
                BAND="2.4GHz"
            fi
        fi
    fi
    
    # Mark current connection
    if [ "$INUSE" = "*" ] || [ "$SSID" = "$CURRENT_SSID" ]; then
        if [ -n "$BAND" ]; then
            MENU_OPTIONS+="✓ ${SSID} (${SIGNAL}%) [${BAND}] [Connected]\n"
        else
            MENU_OPTIONS+="✓ ${SSID} (${SIGNAL}%) [Connected]\n"
        fi
    else
        if [ -z "$SECURITY" ] || [ "$SECURITY" = "--" ]; then
            if [ -n "$BAND" ]; then
                MENU_OPTIONS+="${SSID} (${SIGNAL}%) [${BAND}] [Open]\n"
            else
                MENU_OPTIONS+="${SSID} (${SIGNAL}%) [Open]\n"
            fi
        else
            if [ -n "$BAND" ]; then
                MENU_OPTIONS+="${SSID} (${SIGNAL}%) [${BAND}] [${SECURITY}]\n"
            else
                MENU_OPTIONS+="${SSID} (${SIGNAL}%) [${SECURITY}]\n"
            fi
        fi
    fi
done <<< "$NETWORKS"

# Show menu and get selection
SELECTION=$(echo -e "$MENU_OPTIONS" | $MENU_CMD -l 15 -p "WiFi Networks")

if [ -z "$SELECTION" ]; then
    exit 0
fi

# Handle selection
if [ "$SELECTION" = "Refresh Networks" ]; then
    nmcli device wifi rescan
    sleep 2
elif [[ "$SELECTION" == "Disconnect"* ]]; then
    nmcli device disconnect "$WIFI_DEVICE"
elif [[ "$SELECTION" == *" [Connected]" ]]; then
    # Already connected, do nothing
    exit 0
else
    # Extract SSID (remove signal and security info)
    SSID=$(echo "$SELECTION" | sed 's/^✓ //' | sed 's/ ([0-9]*%) \[.*$//')
    
    # Check if connection profile already exists
    EXISTING_CONN=$(nmcli -t -f NAME connection show | grep -i "^${SSID}$" | head -1)
    
    if [ -n "$EXISTING_CONN" ]; then
        # Connection profile exists, use it (password already saved)
        nmcli connection up "$EXISTING_CONN" >/dev/null 2>&1
    else
        # No saved connection, need to create one
        SECURITY=$(nmcli -t -f SSID,SECURITY device wifi list | grep "^${SSID}:" | cut -d: -f2)
        
        if [ -n "$SECURITY" ] && [ "$SECURITY" != "--" ] && [ "$SECURITY" != "" ]; then
            # Need password - prompt for it
            PASSWORD=$(echo "" | $MENU_CMD -p "Password for ${SSID}:")
            if [ -z "$PASSWORD" ]; then
                exit 0
            fi
            # Connect and save the connection with name so it's remembered
            nmcli device wifi connect "$SSID" password "$PASSWORD" name "$SSID"
        else
            # Open network, no password - connect and save
            nmcli device wifi connect "$SSID" name "$SSID"
        fi
        
        # Connection attempt completed (success or failure handled by nmcli)
    fi
fi
