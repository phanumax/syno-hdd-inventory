#!/bin/bash

#############################################################################
# Simple HDD Inventory Script - Production Safe
# - Supports /dev/sas* and /dev/sd* devices
# - Extract Model, Serial Number, and Type using smartctl only
#############################################################################

set -euo pipefail

# Configuration
readonly REPORT_FILE="hdd_inventory_$(date +%Y%m%d_%H%M%S).txt"

# Auto-detect smartctl location
SMARTCTL_BIN=""
for path in /bin/smartctl /usr/bin/smartctl /sbin/smartctl /usr/sbin/smartctl /usr/local/sbin/smartctl; do
    if [ -x "$path" ]; then
        SMARTCTL_BIN="$path"
        break
    fi
done

# If not found in common paths, try using 'which'
if [ -z "$SMARTCTL_BIN" ]; then
    SMARTCTL_BIN=$(which smartctl 2>/dev/null || echo "")
fi

# Check if smartctl was found
if [ -z "$SMARTCTL_BIN" ] || [ ! -x "$SMARTCTL_BIN" ]; then
    echo "❌ Error: smartctl not found in system"
    echo "   Searched locations:"
    echo "     - /bin/smartctl"
    echo "     - /usr/bin/smartctl"
    echo "     - /sbin/smartctl"
    echo "     - /usr/sbin/smartctl"
    echo "     - /usr/local/sbin/smartctl"
    echo ""
    echo "   Please install smartmontools package."
    exit 1
fi

echo "✅ Found smartctl at: $SMARTCTL_BIN"
readonly SMARTCTL_BIN

#############################################################################
# Step 1: List all disk devices (filter out partitions)
#############################################################################

echo "🔍 Scanning for disk devices..."

# Try /dev/sas* first (for SAS-specific systems)
DISK_DEVICES=$(ls -1 /dev/sas* 2>/dev/null | grep -E -v 'p[0-9]+$' || true)
DEVICE_TYPE="sas"

# If no /dev/sas* found, try /dev/sd* (common SATA/SAS naming)
if [ -z "$DISK_DEVICES" ]; then
    echo "   📌 No /dev/sas* found, trying /dev/sd*..."
    DISK_DEVICES=$(ls -1 /dev/sd[a-z] 2>/dev/null || true)
    DEVICE_TYPE="sd"
fi

# Check if any devices found
if [ -z "$DISK_DEVICES" ]; then
    echo "⚠️  No disk devices found under /dev/sas* or /dev/sd*"
    echo ""
    echo "Please check:"
    echo "  - ls -l /dev/sd*"
    echo "  - ls -l /dev/sas*"
    echo ""
    exit 0
fi

# Count devices
DEVICE_COUNT=$(echo "$DISK_DEVICES" | wc -l)
echo "✅ Found $DEVICE_COUNT disk device(s) using /dev/$DEVICE_TYPE* pattern"
echo ""

#############################################################################
# Step 2: Create Report Header
#############################################################################

# Get Synology system information
SYNO_MODEL=$(cat /proc/sys/kernel/syno_hw_version 2>/dev/null || echo "Unknown")
SYNO_SERIAL=$(cat /proc/sys/kernel/syno_serial 2>/dev/null || echo "Unknown")

{
    echo "================================================================================"
    echo "              Synology NAS Drive Inventory Report"
    echo "================================================================================"
    echo ""
    echo "Synology Model   : $SYNO_MODEL"
    echo "Synology Serial  : $SYNO_SERIAL"
    echo "Report Generated : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Total Devices    : $DEVICE_COUNT"
    echo "Device Pattern   : /dev/$DEVICE_TYPE*"
    echo ""
    echo "================================================================================"
    echo ""
    printf "%-6s | %-12s | %-40s | %-25s | %-8s\n" "Slot" "Device" "Model" "Serial Number" "Type"
    echo "--------------------------------------------------------------------------------"
} > "$REPORT_FILE"

#############################################################################
# Step 3: Scan each device with smartctl
#############################################################################

while IFS= read -r DRIVE_DEVICE; do
    
    # Extract slot number from device name
    DEVICE_NAME=$(basename "$DRIVE_DEVICE")
    
    if [[ "$DEVICE_NAME" =~ ^sas([0-9]+)$ ]]; then
        # SAS device naming: /dev/sas1, /dev/sas2, etc.
        SLOT_NUMBER="${BASH_REMATCH[1]}"
    elif [[ "$DEVICE_NAME" =~ ^sd([a-z])$ ]]; then
        # SD device naming: /dev/sda, /dev/sdb, etc.
        # Convert letter to number (a=1, b=2, c=3, ...)
        LETTER="${BASH_REMATCH[1]}"
        SLOT_NUMBER=$(printf "%d" "'$LETTER")
        SLOT_NUMBER=$((SLOT_NUMBER - 96))  # 'a' is 97 in ASCII, so a=1, b=2, etc.
    else
        # Unknown format, use as-is
        SLOT_NUMBER="?"
    fi
    
    echo "📀 Scanning Slot $SLOT_NUMBER: $DRIVE_DEVICE"
    
    MODEL="N/A"
    SERIAL="N/A"
    DISK_TYPE="Unknown"
    
    # Try SCSI protocol first (common for SAS drives)
    INFO=$("$SMARTCTL_BIN" -i -d scsi "$DRIVE_DEVICE" 2>/dev/null || echo "")
    
    if [ -n "$INFO" ] && echo "$INFO" | grep -qi "product:"; then
        # SCSI/SAS drive detected
        MODEL=$(echo "$INFO" | grep -i 'Product:' | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
        SERIAL=$(echo "$INFO" | grep -i 'Serial number:' | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
        
        # Determine if SAS or SCSI by checking transport protocol
        if echo "$INFO" | grep -qi "Transport protocol:.*SAS"; then
            DISK_TYPE="SAS"
        elif echo "$INFO" | grep -qi "SCSI"; then
            DISK_TYPE="SCSI"
        else
            DISK_TYPE="SAS"  # Default to SAS for SCSI protocol devices
        fi
    else
        # Try SAT protocol for SATA drives
        INFO=$("$SMARTCTL_BIN" -i -d sat "$DRIVE_DEVICE" 2>/dev/null || echo "")
        
        if [ -n "$INFO" ] && echo "$INFO" | grep -qi "Device Model:"; then
            # SATA drive detected
            MODEL=$(echo "$INFO" | grep -i 'Device Model:' | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
            SERIAL=$(echo "$INFO" | grep -i 'Serial Number:' | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
            DISK_TYPE="SATA"
        else
            # Try auto-detect as last resort
            INFO=$("$SMARTCTL_BIN" -i "$DRIVE_DEVICE" 2>/dev/null || echo "")
            
            if [ -n "$INFO" ]; then
                MODEL=$(echo "$INFO" | grep -iE "(Device Model|Product):" | head -n1 | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
                SERIAL=$(echo "$INFO" | grep -iE "Serial (Number|number):" | head -n1 | sed 's/^[^:]*://; s/^[ \t]*//; s/[ \t]*$//')
                
                # Try to determine type from info
                if echo "$INFO" | grep -qi "SATA"; then
                    DISK_TYPE="SATA"
                elif echo "$INFO" | grep -qi "SAS"; then
                    DISK_TYPE="SAS"
                else
                    DISK_TYPE="Unknown"
                fi
            fi
        fi
    fi
    
    # Set default if not found
    [ -z "$MODEL" ] && MODEL="Unable to read"
    [ -z "$SERIAL" ] && SERIAL="Unable to read"
    
    # Write to report
    printf "%-6s | %-12s | %-40s | %-25s | %-8s\n" \
        "$SLOT_NUMBER" \
        "$DRIVE_DEVICE" \
        "${MODEL:0:40}" \
        "${SERIAL:0:25}" \
        "$DISK_TYPE" >> "$REPORT_FILE"
    
    echo "   ├─ Model: $MODEL"
    echo "   ├─ Serial: $SERIAL"
    echo "   └─ Type: $DISK_TYPE"
    echo ""
    
done <<< "$DISK_DEVICES"

#############################################################################
# Step 4: Report Footer
#############################################################################

{
    echo "================================================================================"
    echo ""
    echo "Report completed at: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Total devices scanned: $DEVICE_COUNT"
    echo ""
    echo "✅ All operations were READ-ONLY (safe for production)"
    echo "================================================================================"
} >> "$REPORT_FILE"

#############################################################################
# Final Output
#############################################################################

echo "================================================================================"
echo "✅ Scan completed successfully!"
echo "================================================================================"
echo ""
echo "📄 Report saved to: $REPORT_FILE"
echo "📂 Full path: $(pwd)/$REPORT_FILE"
echo ""

exit 0