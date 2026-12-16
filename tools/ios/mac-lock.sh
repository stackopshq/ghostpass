# Sourced by run-ios-tests.sh before the build: one build at a time on the Mac.
# Copied as is from terrier-ios (ios/tools/mac-lock.sh), the convention shared with
# Domokit and Le Terrier: keep the copies identical.
#
# The runner serves Domokit and the Terrier. GitLab's resource_group queues
# the jobs of ONE project only; two projects met in the same named simulator
# (Domokit's review, 2026-12-07). So the lock lives on the machine:
#   - not under /tmp: a launchd service gets a private TMPDIR, and two
#     private locks never refuse each other;
#   - /Users/Shared is on every Mac and writable by every user (mode 1777);
#   - mkdir is atomic; macOS has no flock(1);
#   - a lock is taken over when its pid is gone or runs another program than
#     the one recorded with it (pids are recycled).
# DerivedData is not locked but kept apart: -derivedDataPath per project.
IOS_RUNNER_LOCK="${IOS_RUNNER_LOCK:-/Users/Shared/ios-runner.lock}"
waited=0
until mkdir "$IOS_RUNNER_LOCK" 2>/dev/null; do
        holder=$(cat "$IOS_RUNNER_LOCK/pid" 2>/dev/null || true)
        recorded=$(cat "$IOS_RUNNER_LOCK/comm" 2>/dev/null || true)
        now=$( [ -n "$holder" ] && ps -p "$holder" -o comm= 2>/dev/null || true)
        # Alive = the same pid still runs the same program it ran when it took
        # the lock. A list of "live-looking" names would read a pid recycled
        # into some other bash as the holder (Domokit's review, 2026-12-07).
        if [ -n "$holder" ] && { [ -z "$now" ] || [ "$now" != "$recorded" ]; }; then
                echo "== stale lock (pid $holder was '$recorded', now '${now:-gone}'), taken over"
                rm -rf "$IOS_RUNNER_LOCK"
                continue
        fi
        # No pid yet: a lock caught between mkdir and its write. Thirty seconds.
        if [ -z "$holder" ] && [ "$waited" -ge 30 ]; then
                echo "== lock without a pid for 30 s, taken over"
                rm -rf "$IOS_RUNNER_LOCK"
                continue
        fi
        [ $((waited % 60)) -eq 0 ] && echo "== waiting for the Mac (held by pid ${holder:-?})"
        sleep 5
        waited=$((waited + 5))
        if [ "$waited" -ge 2400 ]; then
                echo "the Mac stayed busy for 40 minutes; giving up" >&2
                exit 1
        fi
done
ps -p $$ -o comm= >"$IOS_RUNNER_LOCK/comm"
echo $$ >"$IOS_RUNNER_LOCK/pid"
trap 'rm -rf "$IOS_RUNNER_LOCK"' EXIT INT TERM
