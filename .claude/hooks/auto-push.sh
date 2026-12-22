#!/usr/bin/env bash
# Hook Stop : à la fin de chaque tour de Claude, commit et push s'il y a des changements.
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" || exit 0

[ -n "$(git status --porcelain)" ] || exit 0

git add -A
files=$(git diff --cached --name-only | head -5 | tr '\n' ' ')
count=$(git diff --cached --name-only | wc -l | tr -d ' ')
git commit -q -m "Auto : $(date '+%Y-%m-%d %H:%M') — $count fichier(s) : $files" \
  -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || exit 0

if git push -q 2>/tmp/auto-push.err; then
  echo "{\"systemMessage\": \"Auto-push : $count fichier(s) envoyés sur GitHub.\"}"
else
  echo "{\"systemMessage\": \"Auto-push : commit fait, mais le push a échoué (voir git push).\"}"
fi
exit 0
