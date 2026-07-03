# CI/CD Setup Guide

Automate your Turbosteed deployments with GitHub Actions, GitLab CI, or Bitbucket Pipelines.

## Prerequisites

Before setting up CI/CD, you need:

1. Your **Account SID** from the Turbosteed dashboard
2. Your **API Key** from Settings > API Keys
3. Your **Site ID** from your site's settings

---

## GitHub Actions

### Basic Setup

1. Create `.github/workflows/deploy.yml` in your repository:

```yaml
name: Deploy to Turbosteed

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
        run: |
          npm ci
          npm run build

      - name: Deploy to Turbosteed
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist
```

2. Add secrets to your repository:
   - Go to **Settings > Secrets and variables > Actions**
   - Add `TURBOSTEED_ACCOUNT_SID`, `TURBOSTEED_API_KEY`, and `TURBOSTEED_SITE_ID`

### Advanced: Multi-Environment Deployment

Deploy to staging on PR, production on main:

```yaml
name: Deploy

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'npm'

      - run: npm ci
      - run: npm run build

      - uses: actions/upload-artifact@v4
        with:
          name: dist
          path: dist/

  deploy-staging:
    needs: build
    if: github.event_name == 'pull_request'
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - uses: actions/download-artifact@v4
        with:
          name: dist
          path: dist/

      - name: Deploy to Staging
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.STAGING_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist

      - name: Comment PR
        uses: actions/github-script@v7
        with:
          script: |
            github.rest.issues.createComment({
              owner: context.repo.owner,
              repo: context.repo.repo,
              issue_number: context.issue.number,
              body: '🚀 Deployed to staging!'
            })

  deploy-production:
    needs: build
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: production
    steps:
      - uses: actions/download-artifact@v4
        with:
          name: dist
          path: dist/

      - name: Deploy to Production
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.PROD_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist
```

### Advanced: Deploy with CMS Content

Deploy site and update CMS content from markdown files:

```yaml
name: Deploy with Content

on:
  push:
    branches: [main]
    paths:
      - 'src/**'
      - 'content/**'

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'npm'

      - name: Build Site
        run: |
          npm ci
          npm run build

      - name: Deploy Site
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist

      - name: Sync Blog Posts
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
        run: |
          SCHEMA_ID="${{ secrets.BLOG_SCHEMA_ID }}"
          
          for file in content/blog/*.json; do
            echo "Creating entry from $file"
            RESULT=$(npx @turbosteed/cli cms entry create "$SCHEMA_ID" "$file" --json)
            ENTRY_ID=$(echo "$RESULT" | jq -r '.data.entry_id')
            
            echo "Publishing $ENTRY_ID"
            npx @turbosteed/cli cms entry publish "$SCHEMA_ID" "$ENTRY_ID"
          done
```

### Advanced: Using Shell Scripts (No Node.js)

For minimal Docker images without Node.js:

```yaml
name: Deploy (Shell)

on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Build
        run: |
          # Your build commands here
          npm ci && npm run build

      - name: Deploy with Shell Script
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
        run: |
          # Download and run deploy script
          curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/deploy.sh -o deploy.sh
          chmod +x deploy.sh
          ./deploy.sh ./dist
```

---

## GitLab CI

### Basic Setup

Create `.gitlab-ci.yml` in your repository:

```yaml
stages:
  - build
  - deploy

variables:
  NODE_VERSION: "20"

.node-cache:
  cache:
    key: ${CI_COMMIT_REF_SLUG}
    paths:
      - node_modules/

build:
  stage: build
  image: node:${NODE_VERSION}
  extends: .node-cache
  script:
    - npm ci
    - npm run build
  artifacts:
    paths:
      - dist/
    expire_in: 1 hour
  only:
    - main
    - merge_requests

deploy:staging:
  stage: deploy
  image: node:${NODE_VERSION}
  environment:
    name: staging
    url: https://staging.yoursite.com
  script:
    - npx @turbosteed/cli deploy --source ./dist
  variables:
    TURBOSTEED_SITE_ID: $STAGING_SITE_ID
  only:
    - merge_requests

deploy:production:
  stage: deploy
  image: node:${NODE_VERSION}
  environment:
    name: production
    url: https://yoursite.com
  script:
    - npx @turbosteed/cli deploy --source ./dist
  variables:
    TURBOSTEED_SITE_ID: $PROD_SITE_ID
  only:
    - main
  when: manual
```

Add variables in **Settings > CI/CD > Variables**:
- `TURBOSTEED_ACCOUNT_SID`
- `TURBOSTEED_API_KEY` (masked)
- `STAGING_SITE_ID`
- `PROD_SITE_ID`

### Advanced: With Assets and CMS

```yaml
stages:
  - build
  - deploy
  - content

build:
  stage: build
  image: node:20
  script:
    - npm ci
    - npm run build
  artifacts:
    paths:
      - dist/
      - content/

deploy:
  stage: deploy
  image: node:20
  script:
    - npx @turbosteed/cli deploy --source ./dist
  only:
    - main

upload-assets:
  stage: content
  image: node:20
  script:
    - |
      for file in assets/images/*; do
        npx @turbosteed/cli assets upload "$file"
      done
  only:
    - main
  when: manual

sync-content:
  stage: content
  image: node:20
  script:
    - |
      SCHEMA_ID="$BLOG_SCHEMA_ID"
      for file in content/posts/*.json; do
        npx @turbosteed/cli cms entry create "$SCHEMA_ID" "$file"
      done
  only:
    - main
  when: manual
```

---

## Bitbucket Pipelines

### Basic Setup

Create `bitbucket-pipelines.yml`:

```yaml
image: node:20

definitions:
  caches:
    npm: ~/.npm

pipelines:
  branches:
    main:
      - step:
          name: Build
          caches:
            - npm
            - node
          script:
            - npm ci
            - npm run build
          artifacts:
            - dist/**

      - step:
          name: Deploy to Production
          deployment: production
          script:
            - npx @turbosteed/cli deploy --source ./dist

  pull-requests:
    '**':
      - step:
          name: Build
          caches:
            - npm
            - node
          script:
            - npm ci
            - npm run build
          artifacts:
            - dist/**

      - step:
          name: Deploy to Staging
          deployment: staging
          script:
            - export TURBOSTEED_SITE_ID=$STAGING_SITE_ID
            - npx @turbosteed/cli deploy --source ./dist
```

Add repository variables in **Repository settings > Pipelines > Repository variables**:
- `TURBOSTEED_ACCOUNT_SID`
- `TURBOSTEED_API_KEY` (secured)
- `TURBOSTEED_SITE_ID`
- `STAGING_SITE_ID`

### Advanced: Manual Production Deploy

```yaml
image: node:20

pipelines:
  branches:
    main:
      - step:
          name: Build
          script:
            - npm ci
            - npm run build
          artifacts:
            - dist/**

      - step:
          name: Deploy to Staging
          deployment: staging
          script:
            - export TURBOSTEED_SITE_ID=$STAGING_SITE_ID
            - npx @turbosteed/cli deploy --source ./dist

      - step:
          name: Deploy to Production
          deployment: production
          trigger: manual
          script:
            - npx @turbosteed/cli deploy --source ./dist

  custom:
    deploy-with-content:
      - step:
          name: Build and Deploy
          script:
            - npm ci
            - npm run build
            - npx @turbosteed/cli deploy --source ./dist
      - step:
          name: Sync CMS Content
          script:
            - |
              for file in content/*.json; do
                npx @turbosteed/cli cms entry create "$SCHEMA_ID" "$file"
              done
```

---

## Framework-Specific Examples

### React (Create React App)

```yaml
# GitHub Actions
- name: Build
  run: |
    npm ci
    npm run build
  env:
    CI: false  # Prevents treating warnings as errors

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./build
```

### Vue.js

```yaml
- name: Build
  run: |
    npm ci
    npm run build

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./dist
```

### Next.js (Static Export)

```yaml
- name: Build
  run: |
    npm ci
    npm run build
  env:
    NODE_ENV: production

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./out
```

Note: Add `output: 'export'` to your `next.config.js`.

### Angular

```yaml
- name: Build
  run: |
    npm ci
    npm run build -- --configuration production

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./dist/your-app-name
```

### Astro

```yaml
- name: Build
  run: |
    npm ci
    npm run build

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./dist
```

### Hugo

```yaml
- name: Setup Hugo
  uses: peaceiris/actions-hugo@v2
  with:
    hugo-version: 'latest'

- name: Build
  run: hugo --minify

- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: npx @turbosteed/cli deploy --source ./public
```

---

## Complete End-to-End Example

A full workflow with build, test, deploy, and notifications:

```yaml
name: CI/CD Pipeline

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

env:
  NODE_VERSION: '20'

jobs:
  # ===== BUILD =====
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: ${{ env.NODE_VERSION }}
          cache: 'npm'

      - name: Install dependencies
        run: npm ci

      - name: Lint
        run: npm run lint

      - name: Type check
        run: npm run typecheck

      - name: Build
        run: npm run build
        env:
          NODE_ENV: production

      - name: Upload build artifacts
        uses: actions/upload-artifact@v4
        with:
          name: dist
          path: dist/
          retention-days: 1

  # ===== TEST =====
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: ${{ env.NODE_VERSION }}
          cache: 'npm'

      - run: npm ci
      - run: npm test

  # ===== DEPLOY STAGING =====
  deploy-staging:
    needs: [build, test]
    if: github.event_name == 'pull_request'
    runs-on: ubuntu-latest
    environment:
      name: staging
      url: https://staging.yoursite.turbosteed.com
    steps:
      - uses: actions/download-artifact@v4
        with:
          name: dist
          path: dist/

      - name: Deploy to Staging
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.STAGING_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist

      - name: Comment on PR
        uses: actions/github-script@v7
        with:
          script: |
            github.rest.issues.createComment({
              owner: context.repo.owner,
              repo: context.repo.repo,
              issue_number: context.issue.number,
              body: `## 🚀 Staging Deployment\n\nDeployed successfully!\n\n**Preview:** https://staging.yoursite.turbosteed.com`
            })

  # ===== DEPLOY PRODUCTION =====
  deploy-production:
    needs: [build, test]
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment:
      name: production
      url: https://yoursite.com
    steps:
      - uses: actions/download-artifact@v4
        with:
          name: dist
          path: dist/

      - name: Deploy to Production
        env:
          TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
          TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
          TURBOSTEED_SITE_ID: ${{ secrets.PROD_SITE_ID }}
        run: npx @turbosteed/cli deploy --source ./dist

      - name: Notify Slack
        if: success()
        uses: slackapi/slack-github-action@v1
        with:
          payload: |
            {
              "text": "🚀 Production deployment successful!",
              "blocks": [
                {
                  "type": "section",
                  "text": {
                    "type": "mrkdwn",
                    "text": "*Production Deployment*\nCommit: `${{ github.sha }}`\nAuthor: ${{ github.actor }}"
                  }
                }
              ]
            }
        env:
          SLACK_WEBHOOK_URL: ${{ secrets.SLACK_WEBHOOK }}
```

---

## Best Practices

### Security

- **Never commit secrets** - Use CI/CD secret management
- **Mask sensitive values** - Mark API keys as "masked" or "secured"
- **Use environment protection** - Require approval for production deploys
- **Rotate keys regularly** - Update API keys periodically

### Performance

- **Cache dependencies** - Speed up builds with npm/node_modules caching
- **Use artifacts** - Pass built files between jobs instead of rebuilding
- **Parallelize** - Run tests and linting in parallel

### Reliability

- **Pin versions** - Use specific Node.js and action versions
- **Fail fast** - Run quick checks (lint, typecheck) before slow ones
- **Add timeouts** - Prevent stuck jobs from blocking pipelines

### Monitoring

- **Add notifications** - Slack, email, or webhook on deploy
- **Track deployments** - Use GitHub Deployments API
- **Log deploy info** - Output commit SHA and timestamp

---

## Troubleshooting

### "npx: command not found"

Ensure Node.js is installed:
```yaml
image: node:20
```

### "Authentication failure"

- Verify secret names match exactly
- Check secrets are available to the job
- Ensure no whitespace in values

### Build artifacts missing

Pass artifacts between jobs:
```yaml
# GitHub Actions
- uses: actions/upload-artifact@v4
- uses: actions/download-artifact@v4

# GitLab
artifacts:
  paths:
    - dist/

# Bitbucket
artifacts:
  - dist/**
```

### Deployment timeout

Increase timeout or check network:
```yaml
# GitHub Actions
- name: Deploy
  timeout-minutes: 10
  run: npx @turbosteed/cli deploy
```

---

## Next Steps

- [API Guide](api-guide.md) - Direct API usage with curl
- [CLI Reference](cli-reference.md) - All CLI commands and options
- [Shell Scripts](shell-scripts.md) - Deploy without Node.js
