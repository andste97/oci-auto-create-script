# Plan: OCI Instance Auto-Creation with Email Notification (Bash)

Build a bash-based Docker container using OCI CLI to continuously attempt creating the instance from [payload.json](payload.json). The script retries every 60 seconds until successful, sends secure SMTP email via curl with instance details (sanitized for security), and exits cleanly. The script handles both new creation and existing instance scenarios.

## Steps

1. **Create main bash script** ([create_instance.sh](create_instance.sh)) with `set -euo pipefail` that checks if "vpn-cloud-endpoint" instance exists in compartment, attempts creation with retry loop (60-second sleep) if not found, extracts safe instance details with `jq` (display name, shape, region, lifecycle state, public IP if available, sanitized OCIDs showing first-last pattern like "ocid1.instance...abc123"), sends email via `curl --ssl-reqd` with dynamic recipient from `$EMAIL_RECIPIENT` env var, handles both success and "already exists" cases with appropriate email content, logs SMTP errors to stdout without retry, and exits with code 0.

2. **Create Dockerfile** ([Dockerfile](Dockerfile)) using `ubuntu:22.04` base, install dependencies (OCI CLI via silent install, `jq`, `curl`, `ca-certificates`), create non-root user for script execution, copy [create_instance.sh](create_instance.sh) and [payload.json](payload.json) with appropriate permissions, set `WORKDIR` and configure OCI config directory mount point `/root/.oci`, and use `ENTRYPOINT ["/create_instance.sh"]`.

3. **Create configuration templates** including [oci-config.example](oci-config.example) showing OCI config format, [.env.example](.env.example) with `SMTP_SERVER`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `EMAIL_RECIPIENT`, `EMAIL_FROM` variables and security notes about TLS (port 587), and [.dockerignore](.dockerignore) to exclude sensitive files.

4. **Create email message builder function** in script that formats message with headers (From, To, Subject with timestamp), status line (created vs already exists), and safe instance information block with sanitized OCIDs (first segment + "..." + last 6-8 chars), excluding private keys, SSH keys, and internal networking details.

5. **Create documentation** ([README.md](README.md)) with OCI API setup instructions, security notes on information disclosure (sanitized OCIDs, public IPs included, private keys excluded), Docker build/run examples with volume mounts (`-v ~/.oci:/root/.oci:ro` for config, `-v ~/.oci/key.pem:/root/.oci/key.pem:ro` for private key), `--env-file` usage, and troubleshooting section for common OCI CLI and SMTP errors.
