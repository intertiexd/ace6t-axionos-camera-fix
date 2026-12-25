# Fields: SHA-256, byte length, relative path. Only fixed release paths without spaces.
verify_payload() (
    cd "$1" || exit 1
    awk 'NF!=3 || length($1)!=64 || $2 !~ /^[1-9][0-9]*$/ || $3 !~ /^odm\// ||
         index($3,"..") || seen[$3]++ {exit 1}' "$2.sha256" || exit 1
    count=0
    while read -r digest size path; do
        [ -f "$path" ] && [ ! -L "$path" ] || exit 1
        [ "$(wc -c < "$path")" -eq "$size" ] || exit 1
        actual=$(sha256sum "$path") || exit 1
        [ "${actual%% *}" = "$digest" ] || exit 1
        count=$((count+1))
    done < "$2.sha256" || exit 1
    [ "$count" -eq "$3" ]
)
