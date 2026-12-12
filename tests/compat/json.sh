# JSONL assertions for the Bash compatibility suite. Parse each document once.
# Only retain fields used by the assertions. Object keys and string contents
# stay distinct, including literal backslashes and JSON-escaped NULs.
json_string_re='^"([^"\\'$'\001-\037'']|\\(["\\/bfnrt]|u[0-9a-fA-F]{4}))*"'
json_number_re='^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?'

json_space() {
  remaining=${remaining#"${remaining%%[!$' \t\r\n']*}"}
}

json_string() {
  local raw prefix escape cp low piece
  [[ $remaining =~ $json_string_re ]] || return 1
  raw=${BASH_REMATCH[0]}
  remaining=${remaining:${#raw}}
  raw=${raw:1:${#raw}-2}
  string=''
  while [[ $raw == *'\'* ]]; do
    prefix=${raw%%\\*}
    raw=${raw:${#prefix}+1}
    escape=${raw:0:1}
    raw=${raw:1}
    case $escape in
      '"'|/) piece=$escape ;;
      '\') piece='\\' ;;
      b) piece=$'\b' ;; f) piece=$'\f' ;; n) piece=$'\n' ;;
      r) piece=$'\r' ;; t) piece=$'\t' ;;
      u)
        cp=$((16#${raw:0:4})); raw=${raw:4}
        if ((cp >= 0xd800 && cp <= 0xdbff)); then
          [[ $raw == '\u'* && ${raw:2:4} =~ ^[[:xdigit:]]{4}$ ]] || return 1
          low=$((16#${raw:2:4})); raw=${raw:6}
          ((low >= 0xdc00 && low <= 0xdfff)) || return 1
          cp=$((0x10000 + (cp-0xd800)*1024 + low-0xdc00))
        elif ((cp >= 0xdc00 && cp <= 0xdfff)); then
          return 1
        fi
        case $cp in
          0) piece='\0' ;; 92) piece='\\' ;;
          *) printf -v piece '\\U%08x' "$cp"; printf -v piece '%b' "$piece" ;;
        esac ;;
      *) return 1 ;;
    esac
    string+=$prefix$piece
  done
  string+=$raw
}

json_object() {
  local context=$1 key field
  local -A seen=()
  remaining=${remaining:1}; json_space
  if [[ ${remaining:0:1} == '}' ]]; then remaining=${remaining:1}; return 0; fi
  while :; do
    json_string || return 1
    key=$string
    [[ -z ${seen["k$key"]+x} ]] || return 1
    seen["k$key"]=1
    json_space
    [[ ${remaining:0:1} == : ]] || return 1
    remaining=${remaining:1}
    field=ignore
    case "$context/$key" in
      root/name|root/code|root/out|root/err|root/reply|root/summary) field=$key ;;
      summary/actor|summary/state|reply/text) field="$context.$key" ;;
    esac
    json_value "$field" || return 1
    json_space
    case ${remaining:0:1} in
      '}') remaining=${remaining:1}; return 0 ;;
      ',') remaining=${remaining:1}; json_space ;;
      *) return 1 ;;
    esac
  done
}

json_array() {
  remaining=${remaining:1}; json_space
  if [[ ${remaining:0:1} == ']' ]]; then remaining=${remaining:1}; return 0; fi
  while :; do
    json_value ignore || return 1
    json_space
    case ${remaining:0:1} in
      ']') remaining=${remaining:1}; return 0 ;;
      ',') remaining=${remaining:1} ;;
      *) return 1 ;;
    esac
  done
}

json_value() {
  local field=$1 type value=''
  json_space
  case ${remaining:0:1} in
    '{') type=object; json_object "$field" || return 1 ;;
    '[') type=array; json_array || return 1 ;;
    '"') type=string; json_string || return 1; value=$string ;;
    *)
      if [[ $remaining =~ $json_number_re ]]; then
        type=number; value=${BASH_REMATCH[0]}
      elif [[ $remaining =~ ^(true|false|null) ]]; then
        type=literal; value=${BASH_REMATCH[0]}
      else return 1
      fi
      remaining=${remaining:${#value}} ;;
  esac
  if [[ $field != ignore ]]; then cells["$field"]="$type:$value"; fi
}

json_load() {
  local LC_ALL=C.UTF-8 remaining string name prior
  local -A cells
  json_valid=0
  got_summaries=0
  got_actor='' got_state='' got_text=''
  names=() outputs=() errors=() codes=()
  # read -r skips NUL bytes. A NUL in a field name must not turn malformed
  # input into a successful assertion when the record is read line by line.
  if IFS= read -r -d '' remaining <"$1"; then return 1; fi
  while IFS= read -r remaining || [[ -n $remaining ]]; do
    json_space
    [[ -n $remaining ]] || continue
    cells=()
    [[ ${remaining:0:1} == '{' ]] && json_object root || return 1
    json_space
    [[ -z $remaining ]] || return 1
    if [[ -n ${cells[name]+x} ]]; then
      [[ ${cells[name]} == string:* ]] || return 1
      name=${cells[name]#string:}
      for prior in "${names[@]}"; do [[ $prior != "$name" ]] || return 1; done
      names+=("$name")
      outputs+=("${cells[out]-}") errors+=("${cells[err]-}") codes+=("${cells[code]-}")
    fi
    if [[ -n ${cells[summary]+x} ]]; then
      ((++got_summaries))
      got_actor=${cells[summary.actor]-} got_state=${cells[summary.state]-} got_text=${cells[reply.text]-}
    fi
  done < "$1"
  json_valid=1
}

voice() {
  local n=$1 o=$2 e=$3 c=$4 i
  ((json_valid)) || return 1
  for i in "${!names[@]}"; do
    [[ ${names[i]} == "${n//\\/\\\\}" ]] || continue
    [[ ${outputs[i]} == "string:${o//\\/\\\\}" && ${errors[i]} == "string:${e//\\/\\\\}" &&
       ${codes[i]} == "number:$c" ]]
    return
  done
  return 1
}

voices() {
  local name expected
  ((json_valid && ${#names[@]} == $#)) || return 1
  for name in "${names[@]}"; do
    for expected; do
      [[ $name == "${expected//\\/\\\\}" ]] && continue 2
    done
    return 1
  done
}

reply() {
  ((json_valid && got_summaries == 1)) &&
    [[ $got_actor == string:t && $got_state == "string:$1" && $got_text == string:* ]]
}
