# OCI Instance Auto-Creation Script

Automated Docker container that creates an Oracle Cloud Infrastructure (OCI) compute instance using the OCI CLI. The script retries every 60 seconds until successful and sends an email notification upon completion.

## Features

- ✅ Automated OCI instance creation from JSON payload
- ✅ Retry logic with 60-second intervals (handles capacity issues)
- ✅ Duplicate detection (skips creation if instance exists)
- ✅ Secure SMTP email notification with TLS
- ✅ OCID sanitization for security
- ✅ Automatic container shutdown after completion
- ✅ Comprehensive logging to Docker stdout

## Prerequisites

1. **OCI Account** with appropriate permissions to create compute instances
2. **OCI API Key** configured for authentication
3. **SMTP Server Access** (Gmail, Outlook, or custom SMTP server)
4. **Docker** installed on your system

## Setup Instructions

### 1. Generate OCI API Key

If you don't have an OCI API key:

```bash
# Generate RSA key pair
mkdir -p ~/.oci
openssl genrsa -out ~/.oci/key.pem 2048
chmod 600 ~/.oci/key.pem

# Generate public key
openssl rsa -pubout -in ~/.oci/key.pem -out ~/.oci/key_public.pem
```

Upload the public key to OCI:
1. Go to OCI Console → User Settings → API Keys
2. Click "Add API Key"
3. Upload `key_public.pem`
4. Copy the configuration file preview

### 2. Configure OCI CLI

Create `~/.oci/config` file:

```bash
cp oci-config.example ~/.oci/config
```

Edit `~/.oci/config` with your OCI credentials:

```ini
[DEFAULT]
user=ocid1.user.oc1..aaaaaaaa...
fingerprint=xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx:xx
tenancy=ocid1.tenancy.oc1..aaaaaaaa...
region=eu-frankfurt-1
key_file=/root/.oci/key.pem
```

**Important:** The `key_file` path should be `/root/.oci/key.pem` (the path inside the container).

### 3. Configure SMTP Settings

Create `.env` file from template:

```bash
cp .env.example .env
```

Edit `.env` with your SMTP settings (non-sensitive):

```env
SMTP_SERVER=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=your-email@gmail.com
EMAIL_FROM=your-email@gmail.com
EMAIL_RECIPIENT=andreas.stehle2@gmail.com
```

**Create Docker secret for SMTP password:**

```bash
# Create secrets directory
mkdir -p secrets

# Create secret file with your SMTP password
echo "your-smtp-app-password" > secrets/smtp_password.txt

# Secure the file (Linux/macOS)
chmod 600 secrets/smtp_password.txt
```

**Windows (PowerShell):**
```powershell
New-Item -Path secrets -ItemType Directory -Force
"your-smtp-app-password" | Out-File -FilePath secrets\smtp_password.txt -NoNewline -Encoding UTF8
```

**Security Benefits:**
- ✅ Password stored separately from environment variables
- ✅ Not visible in `docker inspect` or process listings
- ✅ Mounted read-only at `/run/secrets/smtp_password`
- ✅ Automatically excluded from git via `.gitignore`
- ✅ Never included in Docker images

#### Gmail Setup
1. Enable 2-Factor Authentication
2. Generate App Password: https://myaccount.google.com/apppasswords
3. Use the app password in `SMTP_PASSWORD`

#### Outlook/Office365 Setup
```env
SMTP_SERVER=smtp.office365.com
SMTP_PORT=587
```

### 4. Create Instance Payload

#### How to Obtain the Payload

The `payload.json` file contains the exact configuration for your OCI instance. You can extract this payload directly from the OCI web console:

1. **Navigate to Instance Creation:**
   - Go to OCI Console → Compute → Instances → Create Instance
   
2. **Configure Your Instance:**
   - Set the name (e.g., `vpn-cloud-endpoint`)
   - Select shape (e.g., `VM.Standard.A1.Flex`)
   - Choose image and operating system
   - Configure networking (VCN, subnet, private IP)
   - Add SSH keys
   - Configure boot volume and other settings

3. **Extract the Payload:**
   - Open your browser's Developer Tools (F12)
   - Go to the **Network** tab
   - Click the **"Create"** button in the OCI Console
   - Find the POST request to `instances` endpoint
   - Right-click the request → Copy → Copy Request Payload
   - Save as `payload.json` in your project directory

4. **Alternative Method - Use Console's REST API:**
   - Some browsers or extensions may show the request differently
   - Look for the request body in the "Payload" or "Request" tab
   - Copy the JSON object and save it

**Example payload structure:**
```json
{
  "displayName": "my-instance-name",
  "compartmentId": "ocid1.compartment.oc1..aaaaaaa...",
  "availabilityDomain": "iAEG:EU-FRANKFURT-1-AD-1",
  "shape": "VM.Standard.A1.Flex",
  "sourceDetails": {
    "sourceType": "image",
    "imageId": "ocid1.image.oc1.eu-frankfurt-1..."
  },
  "createVnicDetails": {
    "subnetId": "ocid1.subnet.oc1.eu-frankfurt-1...",
    "privateIp": "10.0.0.10"
  },
  "shapeConfig": {
    "ocpus": 2,
    "memoryInGBs": 12
  },
  "metadata": {
    "ssh_authorized_keys": "ssh-rsa AAAAB3NzaC1yc2E... your-key-here"
  }
}
```

**Important Notes:**
- The `payload.json` included in this repo is an **example template** with placeholder values
- **You MUST replace it** with your own payload extracted from the OCI console (see steps above)
- The payload is specific to your OCI tenancy (compartment IDs, subnet IDs, etc.)
- You can modify `payload.json` directly to change instance configuration
- After modifying `payload.json`, **no rebuild required** - just restart the container
- Keep example payloads for different instance types for quick switching

### 5. Review Instance Configuration

The instance configuration is in [payload.json](payload.json). This file is **mounted as a volume** (not baked into the Docker image), so you can modify it anytime without rebuilding the container.

⚠️ **IMPORTANT:** The included `payload.json` is an **example template only**. You must replace it with your actual payload extracted from the OCI console (see step 4 above).

Example payload details:
- **Display Name:** `my-instance-name` (change to your desired name)
- **Shape:** `VM.Standard.A1.Flex` (ARM, 2 OCPUs, 12GB RAM)
- **Region:** `EU-FRANKFURT-1` (change to your region)
- **Private IP:** `10.0.0.10` (change to match your subnet)

**Note:** A1.Flex instances often have capacity issues, hence the retry logic.

## Usage

### Option 1: Using Docker Compose (Recommended)

**Build and run:**
```bash
docker-compose up --build
```

**Run in background:**
```bash
docker-compose up -d
```

**View logs:**
```bash
docker-compose logs -f
```

**Stop and remove:**
```bash
docker-compose down
```

The container will automatically stop after successful creation or if the instance already exists.

**Note for Windows users:** Edit [docker-compose.yml](docker-compose.yml) and uncomment the Windows volume paths, commenting out the Linux/macOS paths.

### Option 2: Using Docker CLI

**Build the Docker Image:**
```bash
docker build -t oci-auto-create .
```

**Run the Container:**

**Linux/macOS:**
```bash
docker run --rm \
  -v ~/.oci/config:/root/.oci/config:ro \
  -v ~/.oci/key.pem:/root/.oci/key.pem:ro \
  -v $(pwd)/payload.json:/app/payload.json:ro \
  -v $(pwd)/secrets/smtp_password.txt:/run/secrets/smtp_password:ro \
  --env-file .env \
  oci-auto-create
```

**Windows (PowerShell):**
```powershell
docker run --rm `
  -v ${HOME}/.oci/config:/root/.oci/config:ro `
  -v ${HOME}/.oci/key.pem:/root/.oci/key.pem:ro `
  -v ${PWD}/payload.json:/app/payload.json:ro `
  -v ${PWD}/secrets/smtp_password.txt:/run/secrets/smtp_password:ro `
  --env-file .env `
  oci-auto-create
```

**Windows (CMD):**
```cmd
docker run --rm ^
  -v %USERPROFILE%\.oci\config:/root/.oci/config:ro ^
  -v %USERPROFILE%\.oci\key.pem:/root/.oci/key.pem:ro ^
  -v %CD%\payload.json:/app/payload.json:ro ^
  -v %CD%\secrets\smtp_password.txt:/run/secrets/smtp_password:ro ^
  --env-file .env ^
  oci-auto-create
```

**Run in Background:**
```bash
docker run -d \
  --name oci-creator \
  -v ~/.oci/config:/root/.oci/config:ro \
  -v ~/.oci/key.pem:/root/.oci/key.pem:ro \
  -v $(pwd)/payload.json:/app/payload.json:ro \
  -v $(pwd)/secrets/smtp_password.txt:/run/secrets/smtp_password:ro \
  --env-file .env \
  oci-auto-create
```

**View logs:**
```bash
docker logs -f oci-creator
```

## Security Notes

### Information Sent in Email

**Included (Safe):**
- ✅ Display name
- ✅ Sanitized OCID (e.g., `ocid1.instance.oc1.eu-frankfurt-1...abc12345`)
- ✅ Shape (VM type)
- ✅ Region
- ✅ Lifecycle state
- ✅ Availability domain
- ✅ Public IP address (if assigned)
- ✅ Creation timestamp

**Excluded (Sensitive):**
- ❌ Full OCIDs (partially sanitized)
- ❌ SSH keys
- ❌ Private keys
- ❌ Internal subnet details
- ❌ Security group configurations
- ❌ API credentials

### Credential Management

- **Never commit `.env` file** to version control
- **Never commit `secrets/` directory** contents (protected by `.gitignore`)
- **Never commit OCI config** or private keys
- **Use read-only mounts** (`:ro`) for sensitive files
- **Use App Passwords** for Gmail (not your main password)
- **Docker Secrets** - SMTP password stored in `secrets/smtp_password.txt`
  - Not visible in environment variables
  - Not visible in `docker inspect`
  - Mounted securely at `/run/secrets/smtp_password`
  - Never included in Docker images
- **Enable TLS/SSL** for SMTP (port 587 with STARTTLS)
- **Rotate keys regularly** for production use

## How It Works

1. **Startup:** Container starts and validates environment variables
2. **Check:** Queries OCI for existing instance with the name specified in `payload.json`
3. **Create or Skip:**
   - If exists: Sends "already exists" email and exits
   - If not: Attempts creation every 60 seconds
4. **Retry Logic:** Handles capacity errors and retries automatically
5. **Success:** Sends detailed email notification
6. **Shutdown:** Container exits with code 0

## Troubleshooting

### OCI CLI Errors

**"ServiceError: NotAuthenticated"**
- Check OCI config file path and contents
- Verify API key fingerprint matches OCI console
- Ensure private key is mounted correctly

**"Out of capacity"**
- Normal for A1.Flex instances
- Script will keep retrying automatically
- Try different availability domains in payload.json

**"LimitExceeded"**
- You've reached your service limit
- Check OCI console for quotas
- Request limit increase or use different shape

### SMTP Errors

**"SSL/TLS handshake failed"**
- Verify SMTP_PORT (587 for STARTTLS)
- Check SMTP_SERVER address
- Ensure firewall allows outbound SMTP

**"Authentication failed"**
- For Gmail: Use App Password, not account password
- Verify SMTP_USERNAME and SMTP_PASSWORD
- Check 2FA is enabled (Gmail requirement)

**"Connection refused"**
- Check SMTP_SERVER and SMTP_PORT
- Verify network connectivity from container
- Try alternative SMTP port (465 for SSL)

### Docker Errors

**"OCI runtime create failed"**
- Check volume mount paths exist
- Verify file permissions on .oci directory
- On Windows, ensure paths use forward slashes in -v

**Container exits immediately**
- Check Docker logs: `docker logs <container-id>`
- Verify all required environment variables are set
- Check OCI config syntax

## Files

- **create_instance.sh** - Main bash script with retry logic and Docker secrets support
- **Dockerfile** - Container build instructions
- **docker-compose.yml** - Docker Compose configuration with secrets
- **payload.json** - **EXAMPLE TEMPLATE ONLY** - Replace with your OCI instance configuration extracted from web console
- **oci-config.example** - Template for OCI CLI configuration
- **.env.example** - Template for SMTP environment variables (non-sensitive)
- **secrets/smtp_password.txt.example** - Template for SMTP password secret
- **secrets/.gitignore** - Protects actual secret files from git
- **.dockerignore** - Files excluded from Docker build

## License

This is a personal automation script. Use at your own risk.

## Support

For issues:
1. Check Docker logs for detailed error messages
2. Verify OCI API key configuration
3. Test SMTP credentials manually with `curl`
4. Review payload.json for correct compartment/subnet IDs

## Notes

- The script is designed for **one-time instance creation**
- After success, the container exits and won't restart
- For continuous monitoring, use OCI's native tools
- A1.Flex instances may take hours/days to provision due to capacity
