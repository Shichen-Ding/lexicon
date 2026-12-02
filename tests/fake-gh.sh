#!/bin/sh
cd "${0%/*}" || exit 1
case "$*" in
    'api --hostname github.com user')
        test -f session || { echo 'gh auth login' >&2; exit 1; }
        echo '{"login":"tester","node_id":"account"}'
        ;;
    'auth login --hostname github.com --web --git-protocol https --skip-ssh-key')
        if test -f clipboard-mode; then
            printf 'One-time code (\033[1mTEST-5678\033[0m) copied to clipboard\n'
        else
            echo 'First copy your one-time code: TEST-1234' >&2
        fi
        echo 'Open this URL to continue in your web browser: https://github.com/login/device' >&2
        while ! test -f approved; do sleep 0.05; done
        touch session
        ;;
    'api --hostname github.com repos/tester/lexicon-notebook')
        test -f repository || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
        cat repository
        ;;
    'api --hostname github.com --method POST user/repos --input -')
        cat > create-request
        case "$(cat create-request)" in *'"private":true'*) ;; *) exit 2 ;; esac
        echo '{"full_name":"tester/lexicon-notebook","node_id":"repo","private":true}' > repository
        cat repository
        ;;
    'api --hostname github.com repos/tester/lexicon-notebook/contents/recent-lookups.json')
        test -f recent-lookups.json || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
        cat recent-lookups.json
        ;;
    'api --hostname github.com --method PUT repos/tester/lexicon-notebook/contents/recent-lookups.json --input -')
        cat > history-request
        content=$(sed -n 's/.*"content":"\([^"]*\)".*/\1/p' history-request)
        sha=$(cksum history-request | cut -d ' ' -f 1)
        if test -f recent-lookups.json; then
            oldsha=$(sed -n 's/.*"sha":"\([^"]*\)".*/\1/p' recent-lookups.json)
            case "$(cat history-request)" in *'"sha":"'"$oldsha"'"'*) ;; *) exit 3 ;; esac
        fi
        printf '{"sha":"%s","content":"%s","encoding":"base64"}\n' "$sha" "$content" > recent-lookups.json
        echo '{}'
        ;;
    'api --hostname github.com repos/tester/lexicon-notebook/contents/notebook.json')
        test -f notebook || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
        cat notebook
        ;;
    'api --hostname github.com --method PUT repos/tester/lexicon-notebook/contents/notebook.json --input -')
        cat > put-request
        content=$(sed -n 's/.*"content":"\([^"]*\)".*/\1/p' put-request)
        sha=$(cksum put-request | cut -d ' ' -f 1)
        if test -f notebook; then
            oldsha=$(sed -n 's/.*"sha":"\([^"]*\)".*/\1/p' notebook)
            case "$(cat put-request)" in *'"sha":"'"$oldsha"'"'*) ;; *) exit 3 ;; esac
        fi
        printf '{"sha":"%s","content":"%s","encoding":"base64"}\n' "$sha" "$content" > notebook
        echo '{}'
        ;;
    *) exit 4 ;;
esac
