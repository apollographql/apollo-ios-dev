#!/usr/bin/env bash
#
# Sets the "Claude review" commit status from the reviewer's verdict. The
# verdict is model output, so it is read as data: anything other than a whole
# number of blocking issues is reported as an error, never as a pass.
#
# Usage: report-review-verdict.sh <sha>
# Environment: GH_TOKEN, CI_PASSED, REVIEW_RESULT, VERDICT (the reviewer's
#   structured output), RUN_URL (optional), REPO (default GITHUB_REPOSITORY)

set -euo pipefail
sha="${1:?sha}"
REPO="${REPO:-${GITHUB_REPOSITORY:?}}"

blocking="$(jq -r '.blocking_issues | select(type == "number" and . >= 0 and . == floor) | tostring' \
  <<<"${VERDICT:-}" 2>/dev/null || true)"

if [[ "${CI_PASSED:-}" != "true" ]]; then
  state=error; description="Not run: CI failed or was cancelled"
elif [[ "${REVIEW_RESULT:-}" != "success" ]]; then
  state=error; description="Review did not complete"
elif [[ ! "$blocking" =~ ^[0-9]{1,4}$ ]]; then
  state=error; description="Review finished without a verdict"
elif [[ "$blocking" == "0" ]]; then
  state=success; description="No blocking issues found"
elif [[ "$blocking" == "1" ]]; then
  state=failure; description="1 blocking issue"
else
  state=failure; description="${blocking} blocking issues"
fi

args=(-f state="$state" -f context="Claude review" -f description="$description")
[[ -n "${RUN_URL:-}" ]] && args+=(-f target_url="$RUN_URL")
gh api -X POST "repos/${REPO}/statuses/${sha}" "${args[@]}" >/dev/null
echo "Claude review status: ${state} (${description})"
