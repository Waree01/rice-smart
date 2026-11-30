#!/usr/bin/env bash
# One-shot backend release for RiceSmart (project owner runs this).
# Steps: function secrets -> runtime IAM roles -> deploy rules/indexes/storage/functions.
# Idempotent: re-running only re-deploys. Needs: firebase CLI (logged in),
# gcloud CLI (logged in with the project owner account), and a root .env with
# TYPHOON_API_KEY=<key> (never printed).
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT=ricesmart-2b10d
SA=593220017068-compute@developer.gserviceaccount.com

step() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }

step "1/4 Function secrets (Secret Manager)"
if grep -q '^TYPHOON_API_KEY=.\+' .env 2>/dev/null; then
  grep '^TYPHOON_API_KEY=' .env | cut -d= -f2- | tr -d '\r\n' \
    | firebase functions:secrets:set TYPHOON_API_KEY --data-file -
else
  echo "TYPHOON_API_KEY not found in .env — paste it when prompted:"
  firebase functions:secrets:set TYPHOON_API_KEY
fi
# 'unset' keeps the deploy happy while RAG embedding backends have no key yet.
for s in HUGGINGFACE_API_KEY OPENAI_API_KEY; do
  if ! firebase functions:secrets:access "$s" >/dev/null 2>&1; then
    printf 'unset' | firebase functions:secrets:set "$s" --data-file -
  fi
done

step "2/4 Runtime IAM roles for the functions service account"
if command -v gcloud >/dev/null && gcloud auth list --format='value(account)' 2>/dev/null | grep -q .; then
  for role in roles/datastore.user roles/firebasecloudmessaging.admin \
              roles/firebaseauth.admin roles/secretmanager.secretAccessor; do
    gcloud projects add-iam-policy-binding "$PROJECT" \
      --member="serviceAccount:$SA" --role="$role" --condition=None >/dev/null
    echo "granted $role"
  done
else
  echo "gcloud not logged in — run 'gcloud auth login' and re-run, or grant the roles"
  echo "in the console (docs/FIREBASE_SETUP.md step 6). Continuing with the deploy."
fi

step "3/4 Build functions"
npm --prefix functions ci
npm --prefix functions run build

step "4/4 Deploy rules, indexes, storage rules and functions"
firebase deploy --only firestore:rules,firestore:indexes,storage,functions

step "Done. Verify: firebase functions:list  |  firebase functions:log -n 30"
