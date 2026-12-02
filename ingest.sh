#!/usr/bin/env bash

set -euo pipefail

JSON_FILE="${1:-}"
AUTHOR_ID="${2:-}"
LANGUAGE=$(basename "${JSON_FILE}" .json)

if [[ -z "${JSON_FILE}" || -z "${AUTHOR_ID}" ]]; then
    echo "Usage:"
    echo "  $0 <translation.json> <author-id>"
    echo
    echo "Example:"
    echo "  $0 ~/translations/japanese.json nexus:mitekano23"
    exit 1
fi

if [[ ! -f "${JSON_FILE}" ]]; then
    echo "ERROR: File not found: ${JSON_FILE}"
    exit 1
fi

echo "Checking repository state..."

if [[ -n "$(git status --porcelain)" ]]; then
    echo
    echo "ERROR: Repository is not clean."
    echo "Commit, stash, or discard changes before continuing."
    echo
    git status --short
    exit 1
fi

echo "Repository is clean."

echo
echo "Checking translation file..."

COMMIT_ID=$(grep -oE 'Built from commit: [0-9a-f]{40}' "${JSON_FILE}" | awk '{print $4}')

if [[ -z "${COMMIT_ID}" ]]; then
    echo "ERROR: Could not find 'Built from commit' line."
    exit 1
fi

echo "Built from commit: ${COMMIT_ID}"

HEAD_COMMIT=$(git rev-parse HEAD)

HAS_TODO=0

echo
echo "Searching for untranslated markers..."

if grep -nE '^[[:space:]]*///' "${JSON_FILE}"; then
    echo
    echo "WARNING: Found translation TODO markers (///)."
    HAS_TODO=1
fi

echo
echo "Verifying source commit exists..."

git cat-file -e "${COMMIT_ID}^{commit}"

CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)

if [[ "${CURRENT_BRANCH}" != "main" ]]; then
    echo
    echo "ERROR: Repository must be checked out to main."
    echo "Current branch: ${CURRENT_BRANCH}"
    exit 1
fi

if [[ "${COMMIT_ID}" != "${HEAD_COMMIT}" ]]; then
    INGEST_BRANCH="ingest$(date +%s)-$$"

    echo
    echo "Translation was built from an older commit."
    echo "Creating branch ${INGEST_BRANCH} at ${COMMIT_ID}"

    git branch -f "${INGEST_BRANCH}" "${COMMIT_ID}"
    git checkout "${INGEST_BRANCH}"
else
    INGEST_BRANCH="${CURRENT_BRANCH}"
fi

echo
echo "Running ingest build..."

dotnet build \
    /t:IngestTranslation \
    "/p:TranslatedFile=${JSON_FILE};TranslationAuthor=${AUTHOR_ID}"

echo
echo "Building solution..."

dotnet build

echo
echo "Checking resulting changes..."

CHANGED_FILES=$(git status --porcelain)

echo "${CHANGED_FILES}"

FILE_COUNT=$(echo "${CHANGED_FILES}" | grep -c . || true)

if [[ "${FILE_COUNT}" -eq 0 ]]; then
    echo
    echo "ERROR: Ingest produced no changes."
    exit 1
fi

if [[ "${FILE_COUNT}" -ne 1 ]]; then
    echo
    echo "WARNING: Expected exactly one source file change."
    echo "Please review manually before continuing."
    exit 1
fi

echo
echo "Creating commit..."

git add --all .
git commit -m "Ingest ${LANGUAGE} translation from ${AUTHOR_ID}"

echo
echo "Translation committed."

if [[ "${HAS_TODO}" -ne 0 ]]; then
    echo
    echo "================================================================="
    echo "WARNING: Translation contains /// markers."
    echo "Commit has been created, but automatic merge is being skipped."
    echo "Review translation manually."
    echo "================================================================="
    exit 0
fi

if [[ "${INGEST_BRANCH}" == "${CURRENT_BRANCH}" ]]; then
    echo
    echo "Already on current branch. Nothing to merge."
    exit 0
fi

echo
echo "Returning to ${CURRENT_BRANCH}..."

git checkout "${CURRENT_BRANCH}"

echo
echo "Merging translation..."

git merge -m "Merge ${LANGUAGE} translation from ${AUTHOR_ID}" "${INGEST_BRANCH}"

echo
echo "Final build..."

dotnet build

echo
echo "SUCCESS"
echo "Translation ingested and merged."

if [[ "${INGEST_BRANCH}" != "${CURRENT_BRANCH}" ]]; then
    git branch -d "${INGEST_BRANCH}"
    echo
    echo "Cleaning up ${INGEST_BRANCH}"
    exit 0
fi

