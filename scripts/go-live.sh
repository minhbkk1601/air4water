#!/usr/bin/env bash
# Put the new AIR4WATER site on air4water.com and www.air4water.com (DNS stays at Network Solutions).
# Run in Google Cloud Shell:
#   cd ~/air4water 2>/dev/null && git pull || (git clone https://github.com/minhbkk1601/air4water && cd air4water); bash scripts/go-live.sh
# Safe to re-run: each step is skipped once it is done. Run it again after each step it asks you to do.

PROJECT_ID="${PROJECT_ID:-gokadie-261212-20677}"
REGION="asia-southeast1"
SERVICE="air4water-site"
ROOT="air4water.com"
DOMAINS="air4water.com www.air4water.com"

say() { printf '\n>> %s\n' "$*"; }
fail() { printf '\n>> STOPPED: %s\n>> Send Claude a screenshot of the lines above.\n' "$*"; exit 1; }

gcloud config set project "$PROJECT_ID" >/dev/null 2>&1 || fail "could not select project $PROJECT_ID"

# Step 1: prove to Google that you own air4water.com
if ! gcloud domains list-user-verified --format='value(id)' 2>/dev/null | grep -qx "$ROOT"; then
  say "STEP 1 OF 2 FOR YOU: prove you own $ROOT"
  cat <<TXT
   1. Open the link printed below (Google Search Console), signed in with this same Google account.
   2. If it asks, choose "Domain name provider: Other", then copy the TXT record it shows
      (it starts with google-site-verification=).
   3. In Network Solutions: My Domain Names > air4water.com > Manage > Advanced DNS records > Add TXT record:
         Host: @     Value: google-site-verification=...     TTL: default
      Do NOT delete or change any other record.
   4. Wait 5 to 30 minutes, click VERIFY in Search Console, then run this script again.
TXT
  gcloud domains verify "$ROOT" 2>&1 | grep -Eo 'https://[^ ]+' | head -1
  exit 0
fi
say "$ROOT is verified"

# Step 2: connect both addresses to the site
for D in $DOMAINS; do
  if ! gcloud beta run domain-mappings describe --domain "$D" --region "$REGION" >/dev/null 2>&1; then
    say "Connecting $D"
    gcloud beta run domain-mappings create --service "$SERVICE" --domain "$D" --region "$REGION" --quiet \
      || fail "could not connect $D"
  fi
done

ALL_OK=1
for D in $DOMAINS; do curl -fsS --max-time 10 "https://$D/health" 2>/dev/null | grep -q ok || ALL_OK=0; done
if [ "$ALL_OK" = 1 ]; then
  say "DONE. https://air4water.com and https://www.air4water.com show the new site."
  exit 0
fi

say "STEP 2 OF 2 FOR YOU: in Network Solutions > air4water.com > Advanced DNS records"
cat <<TXT
   KEEP every MX and TXT record (they run your email). Only touch the records listed here.
   a) DELETE any existing A or AAAA record whose Host is @ (blank) or www, and any CNAME for www.
   b) ADD these records:
TXT
for D in $DOMAINS; do
  gcloud beta run domain-mappings describe --domain "$D" --region "$REGION" --format=json \
    | python3 -c 'import json,sys; d=json.load(sys.stdin); [print("      Type: %-6s Host: %-5s Points to: %s" % (r.get("type",""), r.get("name") or "@", r.get("rrdata",""))) for r in d.get("status",{}).get("resourceRecords",[])]'
done
cat <<TXT

>> Google then issues the https certificates by itself: usually 15 minutes to a few hours.
>> Run this script again later: it prints DONE when both addresses work.
TXT
