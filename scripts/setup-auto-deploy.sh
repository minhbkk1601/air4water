#!/usr/bin/env bash
# One-time setup so GitHub publishes the AIR4WATER site to Cloud Run by itself on every push to main.
# Run in Google Cloud Shell AFTER scripts/deploy.sh has worked once:
#   cd ~/air4water && git pull && bash scripts/setup-auto-deploy.sh
# It creates a deploy-only service account that only this GitHub repo can use (no keys are created).

PROJECT_ID="${PROJECT_ID:-gokadie-261212-20677}"
REPO="minhbkk1601/air4water"
SA_NAME="air4water-deployer"
POOL="github"
PROVIDER="air4water-repo"

say() { printf '\n>> %s\n' "$*"; }
fail() { printf '\n>> STOPPED: %s\n>> Send Claude a screenshot of the lines above.\n' "$*"; exit 1; }

gcloud config set project "$PROJECT_ID" >/dev/null || fail "could not select project $PROJECT_ID"
PN="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')" || fail "could not read the project"
SA="$SA_NAME@$PROJECT_ID.iam.gserviceaccount.com"
WIF="projects/$PN/locations/global/workloadIdentityPools/$POOL/providers/$PROVIDER"

say "Turning on the APIs GitHub needs"
gcloud services enable iamcredentials.googleapis.com sts.googleapis.com cloudbuild.googleapis.com \
  artifactregistry.googleapis.com run.googleapis.com --quiet || fail "could not enable APIs"

say "Creating the deploy service account"
gcloud iam service-accounts describe "$SA" >/dev/null 2>&1 || \
  gcloud iam service-accounts create "$SA_NAME" --display-name "AIR4WATER GitHub deployer" || fail "could not create $SA"

say "Giving it deploy permissions"
for ROLE in roles/run.admin roles/cloudbuild.builds.editor roles/storage.admin \
            roles/artifactregistry.admin roles/serviceusage.serviceUsageConsumer roles/logging.viewer; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:$SA" --role "$ROLE" \
    --condition=None --quiet >/dev/null || fail "could not grant $ROLE"
done
gcloud iam service-accounts add-iam-policy-binding "$PN-compute@developer.gserviceaccount.com" \
  --member "serviceAccount:$SA" --role roles/iam.serviceAccountUser --quiet >/dev/null || fail "could not grant actAs"

say "Letting only the GitHub repo $REPO use it (no keys)"
gcloud iam workload-identity-pools describe "$POOL" --location global >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools create "$POOL" --location global --display-name "GitHub" || fail "could not create the pool"
gcloud iam workload-identity-pools providers describe "$PROVIDER" --location global --workload-identity-pool "$POOL" >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" --location global --workload-identity-pool "$POOL" \
    --display-name "air4water repo" --issuer-uri "https://token.actions.githubusercontent.com" \
    --attribute-mapping "google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref" \
    --attribute-condition "assertion.repository == '$REPO' && assertion.ref == 'refs/heads/main'" || fail "could not create the provider"
gcloud iam service-accounts add-iam-policy-binding "$SA" --role roles/iam.workloadIdentityUser --quiet \
  --member "principalSet://iam.googleapis.com/projects/$PN/locations/global/workloadIdentityPools/$POOL/attribute.repository/$REPO" \
  >/dev/null || fail "could not link the repo"

export PATH="$HOME/bin:$PATH"
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  say "Saving the settings in GitHub"
  gh variable set GCP_PROJECT_ID --repo "$REPO" --body "$PROJECT_ID" || fail "could not set a GitHub variable"
  gh variable set GCP_DEPLOY_SA --repo "$REPO" --body "$SA" || fail "could not set a GitHub variable"
  gh variable set GCP_WIF_PROVIDER --repo "$REPO" --body "$WIF" || fail "could not set a GitHub variable"
  gh workflow run deploy.yml --repo "$REPO" --ref main || fail "could not start the workflow"
  cat <<DONE

>> DONE. GitHub now publishes the site by itself after every change.
>> Watch the first run here: https://github.com/$REPO/actions
DONE
else
  cat <<DONE

>> ALMOST DONE. Copy the three lines below and send them to Claude, who will save them in GitHub:
   GCP_PROJECT_ID=$PROJECT_ID
   GCP_DEPLOY_SA=$SA
   GCP_WIF_PROVIDER=$WIF
DONE
fi
