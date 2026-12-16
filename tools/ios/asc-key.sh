# Sourced by release-ios.sh: the App Store Connect key as a file in ASC_KEY_PATH, from
# whichever form the team's variables hold it in. Copied from terrier-ios
# (ios/tools/asc-key.sh): keep the copies identical.
#   ASC_KEY_B64   base64 of the .p8 on one line (maskable)
#   ASC_KEY       the PEM itself
#   ASC_KEY_PATH  a path (a CI file variable), or the PEM pasted into one
# A key written here is mode 600 and removed on exit (CLEAN_KEY).
for name in ASC_KEY_ID ASC_ISSUER_ID; do
        [ -n "${!name:-}" ] || { echo "$name is not set" >&2; exit 1; }
done
CLEAN_KEY=""
key_from_text() {
        ASC_KEY_PATH=$(mktemp -t asc-key-XXXXXXXX)
        chmod 600 "$ASC_KEY_PATH"
        CLEAN_KEY="$ASC_KEY_PATH"
        printf '%s' "$1" >"$ASC_KEY_PATH"
}
if [ -n "${ASC_KEY_B64:-}" ]; then
        key_from_text "$(printf '%s' "$ASC_KEY_B64" | base64 --decode)"
elif [ -n "${ASC_KEY:-}" ]; then
        key_from_text "$ASC_KEY"
elif [ -n "${ASC_KEY_PATH:-}" ] && [ ! -f "$ASC_KEY_PATH" ]; then
        key_from_text "$ASC_KEY_PATH"
elif [ -z "${ASC_KEY_PATH:-}" ]; then
        echo "Set ASC_KEY_B64, ASC_KEY or ASC_KEY_PATH." >&2
        exit 1
fi
grep -q "BEGIN PRIVATE KEY" "$ASC_KEY_PATH" 2>/dev/null || { echo "That is not a .p8 key (no PEM header)." >&2; exit 1; }
export ASC_KEY_PATH ASC_KEY_ID ASC_ISSUER_ID
trap '[ -n "$CLEAN_KEY" ] && rm -f "$CLEAN_KEY"' EXIT INT TERM
