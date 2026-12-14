#!/usr/bin/env bash
# Publish the AIR4WATER site at https://air4water.quadras.digital (Google Cloud Run, same project as GoKadie).
# Run in Google Cloud Shell, from the folder that holds index.html:
#   git clone https://github.com/minhbkk1601/air4water && cd air4water && bash scripts/deploy.sh
# To update later: cd ~/air4water && git pull && bash scripts/deploy.sh
# Safe to re-run: it redeploys the site and skips the domain steps once they are done.

PROJECT_ID="${PROJECT_ID:-gokadie-261212-20677}"
REGION="asia-southeast1"
SERVICE="air4water-site"
DOMAIN="${1:-air4water.quadras.digital}"

say() { printf '\n>> %s\n' "$*"; }
fail() { printf '\n>> STOPPED: %s\n>> Send Claude a screenshot of the lines above.\n' "$*"; exit 1; }

[ -f index.html ] || fail "run this from the folder that contains index.html"
gcloud config set project "$PROJECT_ID" >/dev/null || fail "could not select project $PROJECT_ID"

say "Publishing the site (takes 1 to 3 minutes)"
gcloud run deploy "$SERVICE" --source . --region "$REGION" --allow-unauthenticated \
  --port 8080 --memory 256Mi --cpu 1 --min-instances 0 --max-instances 2 --quiet \
  || fail "the deploy did not finish"
URL="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
say "Site is live at $URL"

if ! gcloud beta run domain-mappings describe --domain "$DOMAIN" --region "$REGION" >/dev/null 2>&1; then
  say "Connecting $DOMAIN"
  gcloud beta run domain-mappings create --service "$SERVICE" --domain "$DOMAIN" --region "$REGION" --quiet \
    || fail "could not connect $DOMAIN (is quadras.digital verified for this Google account?)"
fi

if curl -fsS --max-time 10 "https://$DOMAIN/health" 2>/dev/null | grep -q ok; then
  say "DONE. https://$DOMAIN works."
else
  say "ONE STEP FOR YOU at Porkbun (Domain Management > quadras.digital > DNS), add:"
  gcloud beta run domain-mappings describe --domain "$DOMAIN" --region "$REGION" --format=json \
    | python3 -c 'import json,sys; d=json.load(sys.stdin); [print("   Type: %-6s Host: %-10s Answer: %s" % (r.get("type",""), r.get("name") or "@", r.get("rrdata",""))) for r in d.get("status",{}).get("resourceRecords",[])]'
  cat <<TODO

>> Google then issues the https certificate by itself: usually 15 to 60 minutes.
>> Until then the site already works at: $URL
>> Run this script again later to confirm https://$DOMAIN works.
TODO
fi
