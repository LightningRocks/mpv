#!/bin/bash
# Starts mac-app-build.yml and waits for it. GitHub often has no free Apple silicon
# Mac and cancels the job without running anything, so this starts it again when that
# happens. A build that really ran and failed is not repeated.
#
# Needs GH_TOKEN and GH_REPO. Writes the ID of the current build to $RUN_FILE.

set -u
: "${RUN_FILE:?}" "${BRANCH:=master}" "${TAG:=local}"
POLL="${POLL:-30}"                    # seconds between checks
STUCK_AFTER="${STUCK_AFTER:-900}"     # give up on a run that never got a job
START_LIMIT="${START_LIMIT:-16200}"   # no new tries after 4.5 hours
GIVE_UP="${GIVE_UP:-20400}"           # stop waiting after 5 hours 40 minutes
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"

say() { echo "$(date +%T) $*"; }
finish() { echo "$1" >> "$SUMMARY"; say "$1"; exit "$2"; }

find_run() {
    gh api "repos/$GH_REPO/actions/workflows/mac-app-build.yml/runs?event=workflow_dispatch&per_page=30" \
        --jq "[.workflow_runs[] | select(.display_title == \"mac-app-build $1\") | .id][0] // empty" 2>/dev/null
}

try=0
while [ "$SECONDS" -lt "$START_LIMIT" ]; do
    try=$((try + 1)); tag="$TAG-try-$try"; run=""; begin=$SECONDS; told=""
    if ! gh workflow run mac-app-build.yml --ref "$BRANCH" -f tag="$tag" > /dev/null; then
        say "Try $try: GitHub didn't accept the request, asking again shortly."
        sleep "$POLL"; continue
    fi
    say "Try $try: started."

    while :; do
        [ "$SECONDS" -lt "$GIVE_UP" ] || finish "Ran out of time. Run mac-app again." 1
        sleep "$POLL"
        if [ -z "$run" ]; then
            run="$(find_run "$tag")"
            [ -n "$run" ] && echo "$run" > "$RUN_FILE" && say "Try $try: https://github.com/$GH_REPO/actions/runs/$run"
        fi

        state="" jobs="" ran=""
        if [ -n "$run" ]; then
            # A failed request leaves these empty, which just means checking again
            state="$(gh api "repos/$GH_REPO/actions/runs/$run" --jq '"\(.status) \(.conclusion)"' 2>/dev/null)" || state=""
            counts="$(gh api "repos/$GH_REPO/actions/runs/$run/jobs" \
                --jq '"\(.jobs | length) \([.jobs[] | select((.runner_name // "") != "")] | length)"' 2>/dev/null)" || counts=""
            read -r jobs ran <<< "$counts"
        fi

        if [ "${ran:-0}" -gt 0 ] && [ -z "$told" ]; then told=1; say "Try $try: got a Mac, building."; fi

        case "$state" in
            "completed success") finish "Try $try worked. Download the app from Artifacts on this page." 0 ;;
            completed*)
                [ -n "$ran" ] || continue
                if [ "$ran" -gt 0 ]; then
                    finish "The build itself failed: https://github.com/$GH_REPO/actions/runs/$run" 1
                fi
                say "Try $try: GitHub had no free Mac."
                break ;;
        esac

        # GitHub sometimes never creates the job, and such a run can't be cancelled
        if [ "${jobs:-0}" -eq 0 ] && [ $((SECONDS - begin)) -ge "$STUCK_AFTER" ]; then
            say "Try $try: GitHub got stuck before creating the job."
            break
        fi
    done
done
finish "GitHub had no free Mac in $try tries. Run mac-app again later." 1
