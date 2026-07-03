# TurboSteed Shell Tools

Deploy and manage [TurboSteed](https://www.turbosteed.com) sites using shell scripts. No Node.js required.

## Features

- Deploy sites with a single command
- Manage assets (upload, list, delete)
- Retrieve contact form submissions
- Manage CMS schemas and entries
- Works in any CI/CD environment with bash and curl

## Requirements

- bash 3.2+ (macOS default) or bash 4.x+ (Linux)
- curl
- zip
- jq (optional, but recommended for formatted output)
- A TurboSteed account ([sign up](https://dashboard.turbosteed.com))

## Installation

### Download All Scripts

```bash
curl -sSL https://github.com/turbosteed/shell-tools/archive/main.tar.gz | tar -xz --strip=1
```

### Download Individual Scripts

```bash
curl -sSLO https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/deploy.sh
curl -sSLO https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/assets.sh
curl -sSLO https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/forms.sh
curl -sSLO https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/cms.sh
chmod +x *.sh
```

## Configuration

### Step 1: Get Your Credentials

1. Log in to the [TurboSteed Dashboard](https://dashboard.turbosteed.com)
2. Navigate to **Settings > API Keys**
3. Copy your **Account SID** and **API Key**
4. Navigate to your site and copy the **Site ID**

### Step 2: Set Environment Variables

```bash
export TURBOSTEED_ACCOUNT_SID="your-account-sid"
export TURBOSTEED_API_KEY="your-api-key"
export TURBOSTEED_SITE_ID="your-site-id"
```

For permanent setup, add these to your shell profile (`~/.bashrc`, `~/.zshrc`, etc.).

### Environment Variables Reference

| Variable | Required | Description |
|----------|----------|-------------|
| `TURBOSTEED_ACCOUNT_SID` | Yes | Your account identifier |
| `TURBOSTEED_API_KEY` | Yes | Your API key (keep secret) |
| `TURBOSTEED_SITE_ID` | Yes | Your site identifier |
| `TURBOSTEED_API_BASE` | No | API base URL (defaults to production) |

## Usage

### Deploy a Site

```bash
# Deploy from ./dist (default)
./scripts/deploy.sh

# Deploy from a specific directory
./scripts/deploy.sh ./build

# One-liner (download and run)
curl -sSL https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/deploy.sh | bash -s ./dist
```

**Requirements:**
- Source directory must contain an `index.html` file
- Maximum zip size: 25 MB

### Manage Assets

```bash
# Upload a file
./scripts/assets.sh upload ./images/logo.png

# List first page of assets
./scripts/assets.sh list

# List ALL assets (automatic pagination)
./scripts/assets.sh list --all

# Manual pagination (next page)
./scripts/assets.sh list --page <token>

# Delete an asset
./scripts/assets.sh delete logo.png
```

### Contact Forms

```bash
# List first page of submissions
./scripts/forms.sh list

# List ALL submissions (automatic pagination)
./scripts/forms.sh list --all

# Manual pagination (next page)
./scripts/forms.sh list --page <formId>

# Get a specific submission
./scripts/forms.sh get <formId>
```

### CMS Content

```bash
# List first page of schemas
./scripts/cms.sh schema list

# List ALL schemas (automatic pagination)
./scripts/cms.sh schema list --all

# Create a schema from JSON file
./scripts/cms.sh schema create ./blog-schema.json

# List first page of entries in a schema
./scripts/cms.sh entry list <schemaId>

# List ALL entries (automatic pagination)
./scripts/cms.sh entry list <schemaId> --all

# Create an entry
./scripts/cms.sh entry create <schemaId> ./post.json

# Publish an entry
./scripts/cms.sh entry publish <schemaId> <entryId>
```

## CI/CD Integration

### GitHub Actions

Create `.github/workflows/deploy.yml`:

```yaml
name: Deploy to TurboSteed

on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'npm'

      - name: Install and Build
        run: npm ci && npm run build

      - name: Deploy to TurboSteed
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
        run: |
          curl -sSL https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/deploy.sh | bash -s ./dist
```

### GitLab CI

Create `.gitlab-ci.yml`:

```yaml
stages:
  - build
  - deploy

build:
  stage: build
  image: node:20
  script:
    - npm ci
    - npm run build
  artifacts:
    paths:
      - dist/

deploy:
  stage: deploy
  image: alpine:latest
  dependencies:
    - build
  before_script:
    - apk add --no-cache curl bash zip jq
  script:
    - curl -sSL https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/deploy.sh | bash -s ./dist
  only:
    - main
```

### Bitbucket Pipelines

Create `bitbucket-pipelines.yml`:

```yaml
pipelines:
  branches:
    main:
      - step:
          name: Build
          image: node:20
          caches:
            - node
          script:
            - npm ci
            - npm run build
          artifacts:
            - dist/**

      - step:
          name: Deploy to TurboSteed
          image: alpine:latest
          deployment: production
          script:
            - apk add --no-cache curl bash zip jq
            - curl -sSL https://raw.githubusercontent.com/turbosteed/shell-tools/main/scripts/deploy.sh | bash -s ./dist
```

## Exit Codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | General error |
| 2 | Authentication failure |
| 3 | Resource not found |
| 4 | Operation failed |
| 5 | Invalid input |

## Alternative: Node.js CLI

For a richer CLI experience with better error messages and progress indicators:

```bash
npm install -g @turbosteed/cli
turbosteed deploy
```

See [github.com/turbosteed/cli](https://github.com/turbosteed/cli)

## Support

- [Documentation](https://docs.turbosteed.com)
- [Dashboard](https://dashboard.turbosteed.com)
- Email: support@turbosteed.com

## License

This software is licensed for use with TurboSteed accounts only. See [LICENSE](LICENSE) for full terms.
