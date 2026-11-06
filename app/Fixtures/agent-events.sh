#!/bin/zsh -f
# agent-events.sh <directory> [provider]: plays an agent CLI for the
# attention tests (phase 04). Prints AGENT-READY, then every 0.1 s takes the
# files <directory>/*.event in name order, removes each one and does what its
# line says:
#   hook <Event>     runs "$AIDESK_HOOK" <provider> <Event> with a minimal hook
#                    JSON on stdin, as the CLI would (provider: claude by default)
#   hookjson <Event> [fields]  the same with more JSON fields, e.g.
#                    "background_tasks":[{"type":"shell"}] (phase 20, F30)
#   spawn <seconds>  starts `sleep <seconds>` as a child in the background, as
#                    an agent starts a background command or a helper server
#   osc <payload>    prints OSC 7501 ; <payload>, e.g. state=blocked:kind=permission
#   title <text>     prints OSC 2 ; <text>
#   notify           prints OSC 9 ; done
#   bell             prints BEL
# Every action prints "DID <line>" afterwards. Runs until it is stopped.
directory=$1
provider=${2:-claude}
mkdir -p -- "$directory"
print AGENT-READY
while true; do
  for file in "$directory"/*.event(N); do
    line=$(<"$file")
    rm -f -- "$file"
    case $line in
      hook\ *)
        event=${line#hook }
        print -r -- "{\"hook_event_name\":\"$event\",\"session_id\":\"fixture-session\"}" \
          | "$AIDESK_HOOK" "$provider" "$event"
        ;;
      hookjson\ *)
        rest=${line#hookjson }
        event=${rest%% *}
        # The fields after the event, if any: `hookjson Stop` alone has none.
        fields=${${rest#"$event"}# }
        print -r -- "{\"hook_event_name\":\"$event\",\"session_id\":\"fixture-session\"${fields:+,$fields}}" \
          | "$AIDESK_HOOK" "$provider" "$event"
        ;;
      spawn\ *) sleep "${line#spawn }" & ;;
      osc\ *) printf '\e]7501;%s\a' "${line#osc }" ;;
      title\ *) printf '\e]2;%s\a' "${line#title }" ;;
      notify) printf '\e]9;done\a' ;;
      bell) printf '\a' ;;
    esac
    print -r -- "DID $line"
  done
  sleep 0.1
done
