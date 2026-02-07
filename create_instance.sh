#!/bin/bash

# OCI Instance Auto-Creation Script
# This script checks for an existing OCI instance and creates it if not found.
# It retries every 60 seconds until successful, then sends an email notification.

set -euo pipefail

# ============================================================================
# Configuration & Environment Variables
# ============================================================================

PAYLOAD_FILE="${PAYLOAD_FILE:-/app/payload.json}"
DISPLAY_NAME="vpn-cloud-endpoint"
RETRY_INTERVAL=60

# Required environment variables (will fail if not set due to 'set -u')
: "${SMTP_SERVER:?SMTP_SERVER environment variable is required}"
: "${SMTP_PORT:?SMTP_PORT environment variable is required}"
: "${SMTP_USERNAME:?SMTP_USERNAME environment variable is required}"
: "${EMAIL_FROM:?EMAIL_FROM environment variable is required}"
: "${EMAIL_RECIPIENT:?EMAIL_RECIPIENT environment variable is required}"

# SMTP Password can come from Docker secret or environment variable
if [[ -f "/run/secrets/smtp_password" ]]; then
    SMTP_PASSWORD=$(cat /run/secrets/smtp_password)
    echo "Loaded SMTP password from Docker secret"
elif [[ -n "${SMTP_PASSWORD:-}" ]]; then
    echo "Using SMTP password from environment variable (less secure)"
else
    echo "ERROR: SMTP_PASSWORD not found in Docker secrets or environment variables" >&2
    exit 1
fi

# ============================================================================
# Helper Functions
# ============================================================================

# Sanitize OCID to show only first segment and last 6-8 characters
sanitize_ocid() {
    local ocid="$1"
    if [[ -z "$ocid" || "$ocid" == "null" ]]; then
        echo "N/A"
        return
    fi
    
    # Extract first part (e.g., "ocid1.instance.oc1.eu-frankfurt-1")
    local prefix=$(echo "$ocid" | grep -oE '^ocid1\.[^.]+\.[^.]+\.[^.]+' || echo "ocid1")
    # Extract last 8 characters
    local suffix="${ocid: -8}"
    echo "${prefix}...${suffix}"
}

# Build and send email
send_email() {
    local subject="$1"
    local body="$2"
    local email_file="/tmp/email_message.txt"
    
    # Convert all LF to CRLF in the body (required by SMTP RFC)
    body=$(echo -n "$body" | sed 's/$/\r/')
    
    # Create email message with proper headers and CRLF line endings (required by SMTP)
    printf "From: %s\r\nTo: %s\r\nSubject: %s\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n%s\r\n" \
        "${EMAIL_FROM}" \
        "${EMAIL_RECIPIENT}" \
        "${subject}" \
        "${body}" > "$email_file"

    echo "Sending email notification..."
    
    # Determine SSL/TLS method based on port
    local ssl_flags
    if [[ "${SMTP_PORT}" == "465" ]]; then
        # Port 465 uses implicit SSL (smtps://)
        ssl_flags="--ssl-reqd --insecure"
        local smtp_url="smtps://${SMTP_SERVER}:${SMTP_PORT}"
    else
        # Port 587 and others use STARTTLS
        ssl_flags="--ssl-reqd --insecure"
        local smtp_url="smtp://${SMTP_SERVER}:${SMTP_PORT}"
    fi
    
    # Send email via SMTP with TLS (skip SSL verification for self-signed certificates)
    if curl --url "${smtp_url}" \
        ${ssl_flags} \
        --mail-from "${EMAIL_FROM}" \
        --mail-rcpt "${EMAIL_RECIPIENT}" \
        --user "${SMTP_USERNAME}:${SMTP_PASSWORD}" \
        --upload-file "$email_file" \
        --max-time 40 \
        --connect-timeout 20 \
        --silent --show-error; then
        echo "Email sent successfully to ${EMAIL_RECIPIENT}"
        rm -f "$email_file"
        return 0
    else
        echo "ERROR: Failed to send email via SMTP" >&2
        echo "SMTP Server: ${SMTP_SERVER}:${SMTP_PORT}" >&2
        echo "Recipient: ${EMAIL_RECIPIENT}" >&2
        rm -f "$email_file"
        return 1
    fi
}

# Format instance details for email (sanitized for security)
format_instance_details() {
    local instance_json="$1"
    local status="$2"  # "created" or "exists"
    
    # Extract safe information
    local instance_id=$(echo "$instance_json" | jq -r '.id // .data.id // "N/A"')
    local display_name=$(echo "$instance_json" | jq -r '."display-name" // .data."display-name" // "N/A"')
    local shape=$(echo "$instance_json" | jq -r '.shape // .data.shape // "N/A"')
    local region=$(echo "$instance_json" | jq -r '.region // .data.region // "N/A"')
    local lifecycle_state=$(echo "$instance_json" | jq -r '."lifecycle-state" // .data."lifecycle-state" // "N/A"')
    local time_created=$(echo "$instance_json" | jq -r '."time-created" // .data."time-created" // "N/A"')
    local availability_domain=$(echo "$instance_json" | jq -r '."availability-domain" // .data."availability-domain" // "N/A"')
    
    # Sanitize OCIDs
    local sanitized_id=$(sanitize_ocid "$instance_id")
    
    # Build email body
    local email_body
    if [[ "$status" == "created" ]]; then
        email_body="OCI Instance Created Successfully

Instance has been successfully created!

Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S UTC')

Instance Details:
================
Display Name: ${display_name}
Instance ID: ${sanitized_id}
Shape: ${shape}
Region: ${region}
Lifecycle State: ${lifecycle_state}
Availability Domain: ${availability_domain}
Time Created: ${time_created}

Note: OCIDs are partially sanitized for security.
"
    else
        email_body="OCI Instance Already Exists

The instance '${display_name}' already exists in the specified compartment.

Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S UTC')

Instance Details:
================
Display Name: ${display_name}
Instance ID: ${sanitized_id}
Shape: ${shape}
Region: ${region}
Lifecycle State: ${lifecycle_state}
Availability Domain: ${availability_domain}
Time Created: ${time_created}

No action was taken as the instance is already provisioned.
"
    fi
    
    echo "$email_body"
}

# ============================================================================
# Main Logic
# ============================================================================

echo "========================================"
echo "OCI Instance Auto-Creation Script"
echo "========================================"
echo "Instance Name: ${DISPLAY_NAME}"
echo "Retry Interval: ${RETRY_INTERVAL} seconds"
echo ""

# Extract compartment ID from payload
COMPARTMENT_ID=$(jq -r '.compartmentId' "$PAYLOAD_FILE")
echo "Compartment ID: $(sanitize_ocid "$COMPARTMENT_ID")"
echo ""

# Send startup notification email
STARTUP_EMAIL_BODY="OCI Instance Auto-Creation Script Started

The OCI instance auto-creation script has started running.

Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S UTC')

Configuration:
=============
Instance Name: ${DISPLAY_NAME}
Compartment ID: $(sanitize_ocid "$COMPARTMENT_ID")
Retry Interval: ${RETRY_INTERVAL} seconds

The script will now check if the instance exists and attempt to create it if needed.
You will receive another notification when the instance is created or if it already exists.
"

send_email "OCI Auto-Creation Script Started - ${DISPLAY_NAME}" "$STARTUP_EMAIL_BODY"
echo ""

# Check if instance already exists
echo "Checking for existing instance..."
EXISTING_INSTANCES=$(oci compute instance list \
    --compartment-id "$COMPARTMENT_ID" \
    --display-name "$DISPLAY_NAME" \
    --lifecycle-state RUNNING \
    2>/dev/null || echo '{"data":[]}')

INSTANCE_COUNT=$(echo "$EXISTING_INSTANCES" | jq -r '.data | length')

if [[ "$INSTANCE_COUNT" -gt 0 ]]; then
    echo "Instance '${DISPLAY_NAME}' already exists!"
    EXISTING_INSTANCE=$(echo "$EXISTING_INSTANCES" | jq -r '.data[0]')
    
    # Get full instance details
    INSTANCE_ID=$(echo "$EXISTING_INSTANCE" | jq -r '.id')
    INSTANCE_DETAILS=$(oci compute instance get --instance-id "$INSTANCE_ID" 2>/dev/null || echo "$EXISTING_INSTANCE")
    
    echo "Instance ID: $(sanitize_ocid "$INSTANCE_ID")"
    echo "Lifecycle State: $(echo "$INSTANCE_DETAILS" | jq -r '.data."lifecycle-state" // ."lifecycle-state"')"
    echo ""
    
    # Send notification email
    EMAIL_BODY=$(format_instance_details "$INSTANCE_DETAILS" "exists")
    send_email "OCI Instance Already Exists - ${DISPLAY_NAME}" "$EMAIL_BODY"
    
    echo ""
    echo "Exiting successfully (instance already exists)"
    exit 0
fi

# Instance doesn't exist, try to create it
echo "Instance not found. Starting creation attempts..."
echo ""

ATTEMPT=0
while true; do
    ATTEMPT=$((ATTEMPT + 1))
    echo "----------------------------------------"
    echo "Attempt #${ATTEMPT} - $(date '+%Y-%m-%d %H:%M:%S')"
    echo "----------------------------------------"
    
    # Extract subnet ID from payload
    SUBNET_ID=$(jq -r '.createVnicDetails.subnetId' "$PAYLOAD_FILE")
    
    # Attempt to create the instance
    CREATE_RESPONSE=$(oci compute instance launch \
        --subnet-id "$SUBNET_ID" \
        --from-json "file://${PAYLOAD_FILE}" \
        2>&1 || true)
    
    # Check if creation was successful
    if echo "$CREATE_RESPONSE" | jq -e '.data.id' > /dev/null 2>&1; then
        echo "SUCCESS! Instance created successfully!"
        echo ""
        
        # Extract instance details
        INSTANCE_ID=$(echo "$CREATE_RESPONSE" | jq -r '.data.id')
        echo "Instance ID: $(sanitize_ocid "$INSTANCE_ID")"
        echo "Lifecycle State: $(echo "$CREATE_RESPONSE" | jq -r '.data."lifecycle-state"')"
        echo ""
        
        # Send success email
        EMAIL_BODY=$(format_instance_details "$CREATE_RESPONSE" "created")
        send_email "OCI Instance Created Successfully - ${DISPLAY_NAME}" "$EMAIL_BODY"
        
        echo ""
        echo "========================================"
        echo "Instance creation completed successfully"
        echo "========================================"
        exit 0
    else
        # Creation failed, analyze error
        echo "Creation failed. Error details:"
        echo "$CREATE_RESPONSE" | grep -iE "(error|message|code)" || echo "$CREATE_RESPONSE"
        echo ""
        
        # Check for specific error conditions that might indicate instance exists
        if echo "$CREATE_RESPONSE" | grep -qi "already exists\|duplicate\|conflict"; then
            echo "Instance may already exist. Verifying..."
            VERIFY_INSTANCES=$(oci compute instance list \
                --compartment-id "$COMPARTMENT_ID" \
                --display-name "$DISPLAY_NAME" \
                2>/dev/null || echo '{"data":[]}')
            
            VERIFY_COUNT=$(echo "$VERIFY_INSTANCES" | jq -r '.data | length')
            if [[ "$VERIFY_COUNT" -gt 0 ]]; then
                echo "Confirmed: Instance exists!"
                INSTANCE=$(echo "$VERIFY_INSTANCES" | jq -r '.data[0]')
                INSTANCE_ID=$(echo "$INSTANCE" | jq -r '.id')
                INSTANCE_DETAILS=$(oci compute instance get --instance-id "$INSTANCE_ID" 2>/dev/null || echo "$INSTANCE")
                
                EMAIL_BODY=$(format_instance_details "$INSTANCE_DETAILS" "exists")
                send_email "OCI Instance Already Exists - ${DISPLAY_NAME}" "$EMAIL_BODY"
                
                exit 0
            fi
        fi
        
        echo "Retrying in ${RETRY_INTERVAL} seconds..."
        echo ""
        sleep "$RETRY_INTERVAL"
    fi
done
