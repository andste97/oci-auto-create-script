# Secrets Directory

This directory contains sensitive credentials for Docker secrets.

## Setup

Create your secret files here:

```bash
# Create the secrets directory if it doesn't exist
mkdir -p secrets

# Create SMTP password secret file
echo "your-smtp-app-password" > secrets/smtp_password.txt

# Secure the file (Linux/macOS)
chmod 600 secrets/smtp_password.txt
```

## Files

- **smtp_password.txt** - Your SMTP password (NOT committed to git)
- **smtp_password.txt.example** - Template file showing format

## Security Notes

⚠️ **NEVER commit actual secret files to version control**

- Secret files are excluded via `.gitignore` and `.dockerignore`
- Only `*.example` files are tracked in git
- Docker Compose reads secrets from these files and mounts them securely
- Inside container, secrets are available at `/run/secrets/smtp_password`
- Secrets are not visible in environment variables or container inspect

## Windows Users

```powershell
# Create secret file
New-Item -Path secrets -ItemType Directory -Force
"your-smtp-app-password" | Out-File -FilePath secrets\smtp_password.txt -NoNewline -Encoding UTF8
```

## Verification

Check that your secret file exists:
```bash
ls -la secrets/
```

You should see:
- `smtp_password.txt` (your actual secret, 600 permissions)
- `smtp_password.txt.example` (template)
