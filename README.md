# AIR4WATER website

Static site, no build step. `index.html`, `how-it-works.html`, `team.html`, `contact.html` + `assets/` (header and footer are repeated in each page).

Staging: air4water.quadras.digital (hidden from search engines via `robots.txt` and a `noindex` meta tag; remove both at launch).

Contact form currently opens the visitor's email app addressed to janick@air4water.com. Swap for a form service once the receiving inbox is decided.

## Publishing

Hosted on Google Cloud Run (service `air4water-site`, project shared with GoKadie, region asia-southeast1), with the custom domain mapped through Cloud Run. In Cloud Shell, from this folder: `bash scripts/deploy.sh`. The first run prints the one DNS record to add at Porkbun.

## Automatic deploys

After a one-time `bash scripts/setup-auto-deploy.sh` in Cloud Shell, GitHub Actions (`.github/workflows/deploy.yml`) publishes every push to main to Cloud Run, using Workload Identity Federation (no keys). Until the GitHub variables exist, the workflow is skipped.
