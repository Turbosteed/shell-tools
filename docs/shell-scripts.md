# Shell Scripts Reference

Use Turbosteed from any environment without Node.js. These scripts only require `curl`, `zip`, and optionally `jq`.

## Requirements

- bash 3.2+ (macOS default) or bash 4.x+ (Linux)
- curl
- zip
- jq (optional, but recommended for better output formatting)

## Setup

### Environment Variables

```bash
export TURBOSTEED_ACCOUNT_SID="your-account-sid"
export TURBOSTEED_API_KEY="your-api-key"
export TURBOSTEED_SITE_ID="your-site-id"
export TURBOSTEED_API_BASE="https://api.turbosteed.com"  # Optional
```

Add these to your `~/.bashrc` or `~/.zshrc` for permanent setup.

### Download Scripts

```bash
# Download all scripts
curl -sSL https://github.com/turbosteed/cli/archive/main.tar.gz | tar -xz --strip=2 turbosteed-cli-main/shell

# Or download individually
curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/deploy.sh -o deploy.sh
curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/assets.sh -o assets.sh
curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/forms.sh -o forms.sh
curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/cms.sh -o cms.sh

chmod +x *.sh
```

---

## deploy.sh

Deploy your static site to Turbosteed.

### Usage

```bash
./deploy.sh [source_directory]
```

### Arguments

| Argument | Default | Description |
|----------|---------|-------------|
| `source_directory` | `./dist` | Directory containing your built site |

### Requirements

- `index.html` must exist in the source directory
- Maximum zip size: 25 MB

### Examples

```bash
# Deploy from ./dist
./deploy.sh

# Deploy from a different directory
./deploy.sh ./build

# Deploy React app
npm run build && ./deploy.sh ./build

# Deploy Vue app
npm run build && ./deploy.sh ./dist
```

### Output

```
→ Preparing deployment from ./dist
→ Creating archive...
✓ Archive created (1.2 MB)
→ Requesting upload URL...
✓ Upload URL received
→ Uploading site content...
✓ Upload complete
→ Deploying...
✓ Deploy complete!

Site deployed successfully to Turbosteed.
```

---

## assets.sh

Manage site assets (images, files, documents).

### Commands

#### List Assets

```bash
./assets.sh list [--page TOKEN]
```

**Example:**
```bash
./assets.sh list
```

**Output:**
```
→ Loading assets...
Assets:
  logo.png  15227 bytes
    https://yoursite.turbosteed.com/ts-assets/logo.png

  hero.jpg  245890 bytes
    https://yoursite.turbosteed.com/ts-assets/hero.jpg
```

#### Upload Asset

```bash
./assets.sh upload <file>
```

**Example:**
```bash
./assets.sh upload ./images/photo.jpg
```

**Output:**
```
→ Uploading photo.jpg...
✓ Asset uploaded
  URL: https://yoursite.turbosteed.com/ts-assets/photo.jpg
```

#### Delete Asset

```bash
./assets.sh delete <filename>
```

**Example:**
```bash
./assets.sh delete old-photo.jpg
```

**Output:**
```
→ Deleting old-photo.jpg...
✓ Asset deleted: old-photo.jpg
```

### Batch Upload Example

```bash
#!/bin/bash
# upload-all-images.sh

for file in ./images/*.{jpg,png,gif}; do
  [ -f "$file" ] || continue
  echo "Uploading $(basename "$file")..."
  ./assets.sh upload "$file"
done
```

---

## forms.sh

Retrieve contact form submissions.

### Commands

#### List Submissions

```bash
./forms.sh list [--page FORM_ID]
```

**Example:**
```bash
./forms.sh list
```

**Output:**
```
→ Loading form submissions...

Form Submissions (10):

  ID: abc123
  Date: 06012026
  From: John Doe <john@example.com>
  Subject: Inquiry
  Message: Hello, I have a question about...

More submissions available. Use --page "abc123" to see more.
```

#### Get Single Submission

```bash
./forms.sh get <formId>
```

**Example:**
```bash
./forms.sh get abc123
```

**Output:**
```
→ Loading form submission...

Form Submission Details:

  ID:      abc123
  Date:    06012026
  Name:    John Doe
  Email:   john@example.com
  Subject: Inquiry

  Message:

    Hello, I have a question about your services.
```

### Export All Forms

```bash
#!/bin/bash
# export-forms.sh - Export all forms to a file

./forms.sh list > forms-backup.txt

LAST_FORM=$(./forms.sh list --json 2>/dev/null | jq -r '.forms[-1].formId')
while [ -n "$LAST_FORM" ] && [ "$LAST_FORM" != "null" ]; do
  ./forms.sh list --page "$LAST_FORM" >> forms-backup.txt
  LAST_FORM=$(./forms.sh list --page "$LAST_FORM" --json 2>/dev/null | jq -r '.forms[-1].formId')
done
```

---

## cms.sh

Manage CMS content (schemas and entries).

### Schema Commands

#### List Schemas

```bash
./cms.sh schema list
```

**Output:**
```
→ Loading schemas...

CMS Schemas (2):

  Blog Posts
    ID: blog_posts_abc123
    Mode: custom

  FAQ
    ID: faq_def456
    Mode: custom
```

#### Create Schema

```bash
./cms.sh schema create <file.json>
```

**Schema File Format:**
```json
{
  "display_name": "Blog Posts",
  "schema_mode": "custom",
  "fields": [
    {"name": "title", "type": "text", "required": true, "max_length": 200},
    {"name": "slug", "type": "slug", "source_field": "title", "required": true},
    {"name": "body", "type": "richtext", "required": true},
    {"name": "featured_image", "type": "media", "required": false},
    {"name": "tags", "type": "multiselect", "required": false},
    {"name": "published_date", "type": "date", "required": false}
  ]
}
```

**Example:**
```bash
./cms.sh schema create ./blog-schema.json
```

**Output:**
```
→ Creating schema...
✓ Schema created
  Schema ID: blog_posts_abc123
```

### Entry Commands

#### List Entries

```bash
./cms.sh entry list <schemaId>
```

**Example:**
```bash
./cms.sh entry list blog_posts_abc123
```

**Output:**
```
→ Loading entries...

Entries in schema blog_posts_abc123 (3):

✓ my-first-post
    ID: ent_abc123
    Status: published
    Published: 2026-06-01T10:00:00.000Z

○ draft-post
    ID: ent_def456
    Status: draft

Published entries are accessible via:
  https://{your-site}/cms/index/{schemaPublicId}/page-1.json
```

#### Create Entry

```bash
./cms.sh entry create <schemaId> <file.json>
```

**Entry File Format:**
```json
{
  "title": "My First Blog Post",
  "slug": "my-first-blog-post",
  "body": "# Introduction\n\nWelcome to my blog...",
  "featured_image": "https://example.com/image.jpg",
  "tags": ["tutorial", "getting-started"],
  "published_date": "2026-06-01"
}
```

**Example:**
```bash
./cms.sh entry create blog_posts_abc123 ./post.json
```

**Output:**
```
→ Creating entry...
✓ Entry created (draft)
  Entry ID: ent_xyz789

To publish: ./cms.sh entry publish blog_posts_abc123 ent_xyz789
```

#### Publish Entry

```bash
./cms.sh entry publish <schemaId> <entryId>
```

**Example:**
```bash
./cms.sh entry publish blog_posts_abc123 ent_xyz789
```

**Output:**
```
→ Publishing entry...
✓ Entry published!
```

### Batch Content Publishing

```bash
#!/bin/bash
# publish-posts.sh - Create and publish all posts in a directory

SCHEMA_ID="blog_posts_abc123"

for file in ./content/posts/*.json; do
  [ -f "$file" ] || continue
  
  echo "Creating entry from $(basename "$file")..."
  RESULT=$(./cms.sh entry create "$SCHEMA_ID" "$file" 2>&1)
  
  # Extract entry ID
  ENTRY_ID=$(echo "$RESULT" | grep "Entry ID:" | awk '{print $3}')
  
  if [ -n "$ENTRY_ID" ]; then
    echo "Publishing $ENTRY_ID..."
    ./cms.sh entry publish "$SCHEMA_ID" "$ENTRY_ID"
  fi
  
  echo ""
done
```

---

## Field Types Reference

When creating schemas, use these field types:

| Type | Description | Properties |
|------|-------------|------------|
| `text` | Short text (titles, names) | `max_length` |
| `richtext` | Long content (Markdown) | — |
| `number` | Integer or decimal | — |
| `boolean` | Yes/No toggle | — |
| `date` | Date (YYYY-MM-DD) | — |
| `datetime` | Date and time (ISO 8601) | — |
| `media` | Image URL | `multiple` |
| `select` | Single choice | `options`, `ui_style` |
| `multiselect` | Multiple choice | `options`, `ui_style` |
| `slug` | URL-friendly string | `source_field` |

---

## Exit Codes

All scripts use consistent exit codes:

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | General error |
| 2 | Authentication failure |
| 3 | Resource not found |
| 4 | Operation failed |
| 5 | Invalid input |
| 6 | Configuration error |

---

## CI/CD Integration

### GitHub Actions

```yaml
- name: Deploy
  env:
    TURBOSTEED_ACCOUNT_SID: ${{ secrets.TURBOSTEED_ACCOUNT_SID }}
    TURBOSTEED_API_KEY: ${{ secrets.TURBOSTEED_API_KEY }}
    TURBOSTEED_SITE_ID: ${{ secrets.TURBOSTEED_SITE_ID }}
  run: |
    curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/deploy.sh | bash -s ./dist
```

### GitLab CI

```yaml
deploy:
  stage: deploy
  image: alpine:latest
  before_script:
    - apk add --no-cache curl bash zip jq
  script:
    - curl -sSL https://raw.githubusercontent.com/turbosteed/cli/main/shell/deploy.sh | bash -s ./dist
```

### Docker

```dockerfile
FROM alpine:latest

RUN apk add --no-cache curl bash zip jq

COPY shell/ /scripts/
RUN chmod +x /scripts/*.sh

ENTRYPOINT ["/scripts/deploy.sh"]
```

---

## Troubleshooting

### "curl: command not found"

Install curl:
```bash
# Ubuntu/Debian
apt-get install curl

# Alpine
apk add curl

# CentOS/RHEL
yum install curl
```

### "zip: command not found"

Install zip:
```bash
# Ubuntu/Debian
apt-get install zip

# Alpine
apk add zip

# macOS
brew install zip
```

### "jq: command not found"

The scripts work without jq but output is less formatted. Install for better experience:
```bash
# macOS
brew install jq

# Ubuntu/Debian
apt-get install jq

# Alpine
apk add jq
```

### "base64: invalid option"

macOS and Linux have different base64 flags. The scripts handle this automatically.

### "Authentication failure"

- Check environment variables are set: `echo $TURBOSTEED_API_KEY`
- Ensure no extra whitespace: `export TURBOSTEED_API_KEY="key"` (use quotes)
- Verify credentials in Turbosteed dashboard

---

## Next Steps

- [API Guide](api-guide.md) - Direct API usage with curl
- [CI/CD Setup](ci-cd-setup.md) - Full pipeline configuration
- [CLI Reference](cli-reference.md) - Node.js CLI documentation
