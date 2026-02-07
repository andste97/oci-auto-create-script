FROM python:3.11-slim

# Metadata
LABEL description="OCI Instance Auto-Creation with Email Notification"
LABEL version="1.0"

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Install required dependencies and OCI CLI in one layer, then clean up
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    jq \
    ca-certificates \
    && bash -c "$(curl -L https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)" -- \
    --accept-all-defaults \
    --install-dir /opt/oci-cli \
    --exec-dir /usr/local/bin \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* \
    && find /opt/oci-cli -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true

# Create application directory and .oci directory
WORKDIR /app
RUN mkdir -p /root/.oci

# Copy application files (payload.json mounted as volume)
COPY create_instance.sh /app/

# Make script executable
RUN chmod +x /app/create_instance.sh

# Set environment variable for payload location
ENV PAYLOAD_FILE=/app/payload.json

# Run the script
ENTRYPOINT ["/app/create_instance.sh"]
