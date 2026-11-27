#!/usr/bin/env bash
# ============================================================================
# validate_offline.sh — офлайн-проверки модификации autoXRAY "grimbird-default"
#
# НЕ устанавливает ничего, не требует root, не обращается в сеть, не меняет
# сервер. Требует: bash, jq, python3, base64; envsubst (или python3-эмуляцию).
#
# Проверки:
#   T1  bash -n установщика
#   T2  SHA256 фикстур third_party совпадает с SHA256SUMS.txt
#   T3  встроенный в скрипт deeplink == third_party/DEFAULT.DEEPLINK.pinned,
#       декодируется в JSON, идентичный third_party/DEFAULT.JSON.pinned
#   T4  отпечаток профиля == константе GRIMBIRD_PROFILE_FP в скрипте
#   T5  рендер клиентской JSON-подписки (3 конфига) с фиктивными данными:
#       валидный JSON; routing/dns точно соответствуют DEFAULT.JSON
#       (списки и порядок); outbound-теги proxy/direct/block существуют
#       (ровно по одному), proxy — ПЕРВЫЙ (трафик вне правил уходит через
#       proxy, соответствует GlobalProxy=true); нет balancers и catch-all
#       правил; цели правил существуют; все geo-теги конфигов входят в теги
#       профиля (chunk-safe для iOS)
#   T6  рендер серверного config.json: валидный JSON; удалены противоречащие
#       DEFAULT правила; защитные правила сохранены; инбаунды не изменены
#   T7  рендер nginx-конфига: заголовки routing (deeplink), routing-enable 1,
#       profile-title; при наличии nginx — nginx -t
#   T8  авторские уведомления и лицензия сохранены
#   T9  (опционально) теги JSON существуют в реальных geosite.dat/geoip.dat
#       (GEO_DAT_DIR=... или ../ru-routing-dat рядом с репозиторием)
#   T10 в скрипте нет реальных секретов (UUID/ключи/домены/токены)
# ============================================================================
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/autoXRAY2.sh"
FIX_JSON="$ROOT/third_party/DEFAULT.JSON.pinned"
FIX_DL="$ROOT/third_party/DEFAULT.DEEPLINK.pinned"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/axgd-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0; SKIP=0
ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad()  { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
skip() { echo "  ⚠️  SKIP: $1"; SKIP=$((SKIP+1)); }
sect() { echo; echo "== $1"; }

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}';
    else shasum -a 256 "$1" | awk '{print $1}'; fi
}

sha256_stdin() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum | awk '{print $1}';
    else shasum -a 256 | awk '{print $1}'; fi
}

# envsubst: настоящий, если есть; иначе тестовый shim на python3 (эмуляция).
# Shim кладётся в PATH, чтобы извлечённые из скрипта конвейеры работали как на сервере.
if ! command -v envsubst >/dev/null 2>&1; then
    cat > "$TMP/envsubst" <<'SHIM'
#!/usr/bin/env bash
python3 -c '
import os, re, sys
s = sys.stdin.read()
def rep(m):
    name = m.group(1) or m.group(2)
    return os.environ.get(name, m.group(0))
sys.stdout.write(re.sub(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)", rep, s))
'
SHIM
    chmod +x "$TMP/envsubst"
    PATH="$TMP:$PATH"; export PATH
fi

# Фиктивные (не настоящие!) значения переменных установщика
export DOMAIN="example.com"                       # RFC 2606, зарезервирован
export xray_uuid_vrv="00000000-0000-4000-8000-000000000000"
export xray_shortIds_vrv="0011223344556677"
export socksUser="tstusr"
export socksPasw="tstpass0000000000"
export path_xhttp="abcdef"
export path_subpage="TestPage00000000000"
export WEB_PATH="$TMP/www"
export fpBro="firefox"
export AUTH_CODE="ERR_TEST"
export AUTH_MSG="Test message."
export SCRIPT_DIR="$TMP/xray"
mkdir -p "$WEB_PATH" "$SCRIPT_DIR"

# ----------------------------------------------------------------------------
sect "T1. bash -n (синтаксис установщика)"
if bash -n "$SCRIPT" 2>"$TMP/syntax.err"; then ok "bash -n autoXRAY2.sh"; else bad "bash -n: $(cat "$TMP/syntax.err")"; fi

# ----------------------------------------------------------------------------
sect "T2. SHA256 фикстур"
while read -r want f; do
    got="$(sha256_of "$ROOT/third_party/$f" 2>/dev/null || echo MISSING)"
    if [[ "$got" == "$want" ]]; then ok "SHA256 $f"; else bad "SHA256 $f: $got != $want"; fi
done < "$ROOT/third_party/SHA256SUMS.txt"

# ----------------------------------------------------------------------------
sect "T3/T4. Встроенный deeplink и отпечаток профиля"
EMBEDDED_DL="$(sed -n "s/^GRIMBIRD_DEEPLINK_PINNED='\\(.*\\)'\$/\\1/p" "$SCRIPT")"
FP_CONST="$(sed -n 's/^GRIMBIRD_PROFILE_FP="\(.*\)"$/\1/p' "$SCRIPT")"
FIX_DL_TRIM="$(tr -d '\r\n' < "$FIX_DL")"

if [[ -n "$EMBEDDED_DL" ]]; then ok "deeplink извлечён из скрипта (${#EMBEDDED_DL} симв.)"; else bad "GRIMBIRD_DEEPLINK_PINNED не найден"; fi
if [[ "$EMBEDDED_DL" == "$FIX_DL_TRIM" ]]; then ok "встроенный deeplink == DEFAULT.DEEPLINK.pinned"; else bad "встроенный deeplink отличается от фикстуры"; fi

printf '%s' "${EMBEDDED_DL#happ://routing/onadd/}" | base64 -d > "$TMP/profile.json" 2>/dev/null
if jq -e . "$TMP/profile.json" >/dev/null 2>&1; then ok "deeplink декодируется в валидный JSON"; else bad "deeplink не декодируется в JSON"; fi
if diff -q <(jq -S . "$TMP/profile.json") <(jq -S . "$FIX_JSON") >/dev/null 2>&1; then
    ok "декодированный профиль идентичен DEFAULT.JSON.pinned"
else
    bad "профиль отличается от DEFAULT.JSON.pinned"
fi
FP_CALC="$(jq -S -c 'del(.LastUpdated)' "$TMP/profile.json" | sha256_stdin)"
if [[ "$FP_CALC" == "$FP_CONST" ]]; then ok "отпечаток профиля == GRIMBIRD_PROFILE_FP ($FP_CONST)"; else bad "отпечаток $FP_CALC != $FP_CONST"; fi

# ----------------------------------------------------------------------------
sect "T5. Клиентская JSON-подписка (рендер с фиктивными данными)"
# Извлекаем реальные блоки скрипта по якорям.
# print_config: от "print_config() {" до первого "}" В ПОСЛЕ закрывающего "TPL"
awk '
  /^print_config\(\) \{$/ {f=1}
  f {print}
  f && /^TPL$/ {t=1; next}
  t && /^\}$/ {exit}
' "$SCRIPT" > "$TMP/func.sh"
sed -n "/^OUT_XHTTP='/,/^}'\$/p"      "$SCRIPT" > "$TMP/out1.sh"
sed -n "/^OUT_VISION='/,/^}'\$/p"     "$SCRIPT" > "$TMP/out2.sh"
sed -n "/^HYSTERIA2='/,/^}'\$/p"      "$SCRIPT" > "$TMP/out3.sh"
G1=$(grep -n '^# Порядок в клиентском конфиге' "$SCRIPT" | cut -d: -f1)
G2=$(awk -v s="${G1:-0}" 'NR>=s && /^\) \| envsubst/ {print NR; exit}' "$SCRIPT")
if [[ -n "${G1:-}" && -n "${G2:-}" ]]; then sed -n "${G1},${G2}p" "$SCRIPT" > "$TMP/gen.sh"; else : > "$TMP/gen.sh"; fi

if [[ -s "$TMP/func.sh" && -s "$TMP/out1.sh" && -s "$TMP/out2.sh" && -s "$TMP/out3.sh" && -s "$TMP/gen.sh" ]]; then
    ok "блоки print_config/OUT_*/генерации извлечены из скрипта"
    ( . "$TMP/func.sh"; . "$TMP/out1.sh"; . "$TMP/out2.sh"; . "$TMP/out3.sh"; . "$TMP/gen.sh" ) >"$TMP/gen.out" 2>"$TMP/gen.err"
else
    bad "не удалось извлечь блоки print_config/OUT_*/генерации"
fi

SUBJSON="$WEB_PATH/$path_subpage.json"
if [[ -s "$SUBJSON" ]] && jq -e . "$SUBJSON" >/dev/null 2>&1; then
    ok "подписка — валидный JSON ($(jq 'length' "$SUBJSON") конфига(ов))"
else
    bad "подписка не сгенерирована или невалидна: $(head -c 300 "$TMP/gen.err" 2>/dev/null)"
    echo "ИТОГ: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"; exit 1
fi
if [[ "$(jq 'length' "$SUBJSON" 2>/dev/null)" == "3" ]]; then ok "3 конфига: XHTTP, VISION, HYSTERIA2"; else bad "ожидалось 3 конфига"; fi

# Эталонные списки из фикстуры DEFAULT
jq -c '.DirectSites' "$FIX_JSON" > "$TMP/ds.json"
jq -c '.DirectIp'    "$FIX_JSON" > "$TMP/di.json"
jq -c '.ProxySites'  "$FIX_JSON" > "$TMP/ps.json"
DOMDNS="$(jq -r '.DomesticDNSDomain' "$FIX_JSON")"
REMDNS="$(jq -r '.RemoteDNSDomain' "$FIX_JSON")"

ALL_OK=1
for i in 0 1 2; do
    C="$TMP/c$i.json"; jq ".[$i]" "$SUBJSON" > "$C" 2>/dev/null || { bad "конфиг #$i не извлечён"; ALL_OK=0; continue; }
    tags=$(jq -r '[.outbounds[].tag] | join(",")' "$C")
    [[ "$tags" == "proxy,direct,block" ]] || { bad "#$i outbounds: $tags (ожидалось proxy,direct,block)"; ALL_OK=0; }
    # --- outbound по умолчанию: в Xray несовпавший трафик идёт в ПЕРВЫЙ outbound ---
    first_ob=$(jq -r '.outbounds[0].tag // empty' "$C")
    [[ "$first_ob" == "proxy" ]] || { bad "#$i первый outbound '$first_ob' != proxy — трафик вне правил пойдёт не через прокси"; ALL_OK=0; }
    # --- proxy, direct и block существуют (ровно по одному) ---
    for t in proxy direct block; do
        n=$(jq --arg t "$t" '[.outbounds[].tag | select(. == $t)] | length' "$C")
        [[ "$n" == "1" ]] || { bad "#$i outbound '$t': найдено $n (нужен ровно 1)"; ALL_OK=0; }
    done
    # --- ничто не переопределяет выход по умолчанию: balancers отсутствуют ---
    bals=$(jq '(.routing.balancers // []) | length' "$C")
    [[ "$bals" == "0" ]] || { bad "#$i присутствует routing.balancers ($bals)"; ALL_OK=0; }
    # --- все правила ссылаются на существующие outbound-теги ---
    dangling=$(jq -r '[.routing.rules[].outboundTag] | unique | .[]' "$C" | while read -r t; do
        [[ -n "$t" ]] || { echo "(пустой outboundTag)"; continue; }
        jq -e --arg t "$t" 'any(.outbounds[]; .tag == $t)' "$C" >/dev/null || echo "$t"
    done)
    [[ -z "$dangling" ]] || { bad "#$i правила ссылаются на несуществующие outbound: $dangling"; ALL_OK=0; }
    # --- нет catch-all правил без селекторов (иначе перехватили бы трафик по умолчанию) ---
    catchall=$(jq '[.routing.rules[] | select(((.domain // []) | length) == 0 and ((.ip // []) | length) == 0 and ((.port // "") | length) == 0 and ((.protocol // []) | length) == 0 and ((.inboundTag // []) | length) == 0)] | length' "$C")
    [[ "$catchall" == "0" ]] || { bad "#$i найдено catch-all правил без селекторов: $catchall"; ALL_OK=0; }
    [[ "$(jq -r '.routing.domainStrategy' "$C")" == "IPIfNonMatch" ]] || { bad "#$i domainStrategy"; ALL_OK=0; }
    nrules=$(jq '.routing.rules | length' "$C")
    [[ "$nrules" == "3" ]] || { bad "#$i rules=$nrules (ожидалось 3: proxy-domains, direct-domains, direct-ip)"; ALL_OK=0; }
    diff -q <(jq -S -c '.routing.rules[0].domain' "$C") <(jq -S -c '.' "$TMP/ps.json") >/dev/null || { bad "#$i ProxySites не совпадают с DEFAULT"; ALL_OK=0; }
    [[ "$(jq -r '.routing.rules[0].outboundTag' "$C")" == "proxy" ]] || { bad "#$i rule0 tag"; ALL_OK=0; }
    diff -q <(jq -c '.routing.rules[1].domain' "$C") <(jq -c '.' "$TMP/ds.json") >/dev/null || { bad "#$i DirectSites не совпадают с DEFAULT (порядок важен)"; ALL_OK=0; }
    [[ "$(jq -r '.routing.rules[1].outboundTag' "$C")" == "direct" ]] || { bad "#$i rule1 tag"; ALL_OK=0; }
    diff -q <(jq -c '.routing.rules[2].ip' "$C") <(jq -c '.' "$TMP/di.json") >/dev/null || { bad "#$i DirectIp не совпадают с DEFAULT"; ALL_OK=0; }
    [[ "$(jq -r '.routing.rules[2].outboundTag' "$C")" == "direct" ]] || { bad "#$i rule2 tag"; ALL_OK=0; }
    bcnt=$(jq '[.routing.rules[] | select(.outboundTag=="block")] | length' "$C")
    [[ "$bcnt" == "0" ]] || { bad "#$i найдены block-правила ($bcnt) — в DEFAULT BlockSites/BlockIp пусты"; ALL_OK=0; }
    diff -q <(jq -c '.dns.servers[0].domains' "$C") <(jq -c '.' "$TMP/ds.json") >/dev/null || { bad "#$i dns domestic domains != DirectSites"; ALL_OK=0; }
    [[ "$(jq -r '.dns.servers[0].address' "$C")" == "$DOMDNS" ]] || { bad "#$i domestic DNS address != $DOMDNS"; ALL_OK=0; }
    [[ "$(jq -r '.dns.servers[0].skipFallback' "$C")" == "true" ]] || { bad "#$i skipFallback != true"; ALL_OK=0; }
    [[ "$(jq -r '.dns.servers[1]' "$C")" == "$REMDNS" ]] || { bad "#$i remote DNS != $REMDNS"; ALL_OK=0; }
    # каждый ключ DnsHosts профиля присутствует в dns.hosts конфига с тем же значением
    hosts_bad=0
    while IFS=$'\t' read -r k v; do
        got=$(jq -r --arg k "$k" '.dns.hosts[$k] // empty' "$C")
        [[ "$got" == "$v" ]] || hosts_bad=1
    done < <(jq -r '.DnsHosts | to_entries[] | [.key, .value] | @tsv' "$FIX_JSON")
    [[ "$hosts_bad" == "0" ]] || { bad "#$i dns.hosts не содержит DnsHosts профиля"; ALL_OK=0; }
    [[ "$(jq -r '.dns.hosts["common.dot.dns.yandex.net"] // empty' "$C")" == "77.88.8.8" ]] || { bad "#$i нет bootstrap-pin common.dot.dns.yandex.net -> 77.88.8.8"; ALL_OK=0; }
    sn=$(jq '[.inbounds[] | select(.sniffing.enabled==true)] | length' "$C")
    [[ "$sn" -ge 3 ]] || { bad "#$i sniffing выключен на инбаундах ($sn/3)"; ALL_OK=0; }
    proto=$(jq -r '.outbounds[0].protocol' "$C")
    [[ "$proto" == "vless" || "$proto" == "hysteria" ]] || { bad "#$i протокол proxy-outbound: $proto"; ALL_OK=0; }
    itags=$(jq -r '[.inbounds[].tag] | join(",")' "$C")
    [[ "$itags" == "socks-in,socks-sb,http-in" ]] || { bad "#$i инбаунды изменены: $itags"; ALL_OK=0; }
done
# Дефолт профиля (GlobalProxy=true) совпадает с дефолтным outbound JSON-конфигов
GP=$(jq -r '.GlobalProxy // empty' "$TMP/profile.json")
FO=$(jq -r '.[0].outbounds[0].tag // empty' "$SUBJSON" 2>/dev/null)
if [[ "$GP" == "true" && "$FO" == "proxy" ]]; then
    ok "GlobalProxy=true (профиль DEFAULT) ⟹ дефолтный выход proxy: во всех конфигах первый outbound — proxy, несовпавший трафик идёт через прокси"
else
    bad "рассогласование дефолтного выхода: GlobalProxy='$GP', первый outbound='$FO' (ожидалось true/proxy)"
fi
[[ "$ALL_OK" == "1" ]] && ok "все 3 конфига точно соответствуют DEFAULT.JSON (правила, порядок, DNS, hosts, инбаунды, outbounds)"

# geo-теги конфигов ⊆ теги профиля (chunk-safe / asset-safe)
jq -r '[.[] | .. | strings | select(test("^(geosite|geoip):"))] | unique | .[]' "$SUBJSON" 2>/dev/null | sort -u > "$TMP/cfg_tags.txt"
jq -r '(.DirectSites[], .ProxySites[], .BlockSites[], .DirectIp[], .ProxyIp[], .BlockIp[])' "$TMP/profile.json" | sort -u > "$TMP/profile_tags.txt"
if comm -23 "$TMP/cfg_tags.txt" "$TMP/profile_tags.txt" | grep -q .; then
    bad "в конфигах есть теги вне профиля: $(comm -23 "$TMP/cfg_tags.txt" "$TMP/profile_tags.txt" | tr '\n' ' ')"
else
    ok "все geo-теги конфигов входят в профиль (UseChunkFiles-безопасно)"
fi
if grep -E '^(geosite:(category-ads|category-ip-geo-detect|f-droid|category-ru)|geoip:none)$' "$TMP/cfg_tags.txt" >/dev/null 2>&1 \
   || grep -E '^domain:(ru|su|xn--p1ai)$' "$TMP/cfg_tags.txt" >/dev/null 2>&1; then
    bad "в конфигах остались старые несовместимые теги autoXRAY"
else
    ok "несовместимые теги autoXRAY (category-ads, f-droid, category-ip-geo-detect, category-ru, domain:ru/su) удалены"
fi

# ----------------------------------------------------------------------------
sect "T6. Серверный config.json (рендер с фиктивными данными)"
S1=$(grep -n "^cat << 'EOF' | envsubst > " "$SCRIPT" | cut -d: -f1)
S2=$(awk -v s="${S1:-0}" 'NR>s && /^EOF$/ {print NR; exit}' "$SCRIPT")
if [[ -n "${S1:-}" && -n "${S2:-}" ]]; then
    sed -n "$((S1+1)),$((S2-1))p" "$SCRIPT" | envsubst > "$TMP/server.json"
else
    : > "$TMP/server.json"
fi
if jq -e . "$TMP/server.json" >/dev/null 2>&1; then ok "серверный конфиг — валидный JSON"; else bad "серверный конфиг невалиден/не извлечён"; fi
r=$(jq -c '[.routing.rules[]]' "$TMP/server.json" 2>/dev/null)
if echo "$r" | jq -e 'any(.[]; .protocol? != null)' >/dev/null 2>&1; then bad "осталось protocol-правило (bittorrent)"; else ok "bittorrent-блокировка удалена (DEFAULT не блокирует торренты)"; fi
if echo "$r" | jq -e 'any(.[]; (.domain? // []) | any(test("category-ads")))' >/dev/null 2>&1; then bad "осталась блокировка category-ads"; else ok "блокировка category-ads удалена (DEFAULT не блокирует рекламу)"; fi
if echo "$r" | jq -e 'any(.[]; (.domain? // []) | any(test("ifconfig|checkip|ipify|2ip|ip-geo-detect")))' >/dev/null 2>&1; then bad "остались ip-детект блокировки"; else ok "ip-детект блокировки удалены (в DEFAULT эти сайты идут через прокси)"; fi
if echo "$r" | jq -e 'any(.[]; (.ip? // []) | any(.=="geoip:private")) and any(.[]; .port? == "25, 135, 137-139, 445") and any(.[]; (.domain? // []) | any(.=="geosite:private"))' >/dev/null 2>&1; then
    ok "защитные правила сервера сохранены (geoip:private, порты 25/135/137-139/445, geosite:private)"
else
    bad "защитные правила сервера повреждены"
fi
it=$(jq -r '[.inbounds[].tag] | join(",")' "$TMP/server.json" 2>/dev/null)
[[ "$it" == "vsRAWtlsVISION,Hysteria2,vsXHTTPtls,socks5" ]] && ok "инбаунды сервера не изменены ($it)" || bad "инбаунды сервера: $it"
ot=$(jq -r '[.outbounds[].tag] | join(",")' "$TMP/server.json" 2>/dev/null)
[[ "$ot" == "direct,block,warp" ]] && ok "аутбаунды сервера не изменены ($ot)" || bad "аутбаунды сервера: $ot"

# ----------------------------------------------------------------------------
sect "T7. Nginx-конфиг подписки (рендер с фиктивными данными)"
NGINX_web_proxy="$(sed -n "/^    NGINX_web_proxy='    # web proxy/,/^    }'/p" "$SCRIPT" | sed "1s/^    NGINX_web_proxy='//; \$s/}'\$//")"
export NGINX_web_proxy
export GRIMBIRD_DEEPLINK="$EMBEDDED_DL"
export CONFIG_PATH="$TMP/nginx.conf"
N1=$(grep -n '^# Конфиг Nginx с ОЗУ-буферами' "$SCRIPT" | cut -d: -f1)
N2=$(awk -v s="${N1:-0}" 'NR>s && /^cat <<EOF > / {print NR; exit}' "$SCRIPT")
N3=$(awk -v s="${N2:-0}" 'NR>s && /^EOF$/ {print NR; exit}' "$SCRIPT")
if [[ -n "${N2:-}" && -n "${N3:-}" ]]; then
    { echo 'cat <<EOF > "$CONFIG_PATH"'; sed -n "$((N2+1)),$((N3-1))p" "$SCRIPT"; echo 'EOF'; } > "$TMP/render_nginx.sh"
    bash "$TMP/render_nginx.sh" >"$TMP/nginx_render.err" 2>&1
fi
if [[ -s "$CONFIG_PATH" ]]; then ok "nginx-конфиг отрендерен ($(wc -l < "$CONFIG_PATH" | tr -d ' ') строк)"; else bad "nginx-конфиг не отрендерился: $(cat "$TMP/nginx_render.err" 2>/dev/null)"; fi
grep -q "add_header routing-enable 1;" "$CONFIG_PATH" && ok "routing-enable 1" || bad "routing-enable != 1"
HDR_DL="$(sed -n 's/^        add_header routing "\(.*\)";$/\1/p' "$CONFIG_PATH")"
[[ "$HDR_DL" == "$EMBEDDED_DL" ]] && ok "заголовок routing = deeplink GrimbirdVPN Default" || bad "заголовок routing не совпадает с deeplink"
PT="$(sed -n 's/^        add_header profile-title "base64:\(.*\)";$/\1/p' "$CONFIG_PATH")"
[[ "$(printf '%s' "$PT" | base64 -d 2>/dev/null)" == "autoXRAY Grimbird" ]] && ok "profile-title = autoXRAY Grimbird" || bad "profile-title: '$PT'"
grep -q "location = /${path_subpage}.json" "$CONFIG_PATH" && ok "location подписки на месте" || bad "location подписки пропал"
grep -q "grpc_pass grpc://127.0.0.1:3333;" "$CONFIG_PATH" && ok "XHTTP endpoint не изменён" || bad "XHTTP endpoint повреждён"
grep -q "listen unix:/dev/shm/nginx.sock proxy_protocol;" "$CONFIG_PATH" && ok "fallback-сокет VISION не изменён" || bad "fallback-сокет повреждён"
if command -v nginx >/dev/null 2>&1; then
    printf 'events {}\nhttp {\n include %s;\n}\n' "$CONFIG_PATH" > "$TMP/nginx_full.conf"
    if nginx -t -c "$TMP/nginx_full.conf" >/dev/null 2>&1; then ok "nginx -t (синтаксис)"; else bad "nginx -t провалился:"; nginx -t -c "$TMP/nginx_full.conf" 2>&1 | head -5; fi
else
    skip "nginx не установлен локально — nginx -t пропущен (структурные проверки пройдены)"
fi

# ----------------------------------------------------------------------------
sect "T8. Авторские уведомления и лицензия"
grep -q "github.com/xVRVx/autoXRAY" "$SCRIPT" && ok "ссылка на оригинальный проект сохранена" || bad "ссылка на xVRVx/autoXRAY удалена"
grep -q "Поддержать автора" "$SCRIPT" && ok "«Поддержать автора» сохранено" || bad "«Поддержать автора» удалено"
grep -q "GNU GPL v3" "$SCRIPT" && ok "указание лицензии GPL-3.0 в заголовке скрипта" || bad "нет указания GPL-3.0"
grep -q "GrimbirdUsers/ru-routing-dat" "$SCRIPT" && ok "атрибуция Grimbird ru-routing-dat" || bad "нет атрибуции Grimbird"
[[ -f "$ROOT/LICENSE" ]] && ok "LICENSE (GPL-3.0) в репозитории" || bad "LICENSE отсутствует"

# ----------------------------------------------------------------------------
sect "T9. Теги в реальных гео-базах Grimbird (опционально)"
DAT_DIR="${GEO_DAT_DIR:-}"
[[ -z "$DAT_DIR" && -d "$ROOT/../ru-routing-dat" ]] && DAT_DIR="$(cd "$ROOT/../ru-routing-dat" && pwd)"
if [[ -n "$DAT_DIR" && -f "$DAT_DIR/geosite.dat" && -f "$DAT_DIR/geoip.dat" ]] && command -v python3 >/dev/null 2>&1; then
    gs=$(grep '^geosite:' "$TMP/cfg_tags.txt" | sed 's/^geosite://' || true)
    gi=$(grep '^geoip:'   "$TMP/cfg_tags.txt" | sed 's/^geoip://' || true)
    printf '%s\n' $gs | jq -R . | jq -s -c . > "$TMP/gs_arr.json"
    printf '%s\n' $gi | jq -R . | jq -s -c . > "$TMP/gi_arr.json"
    jq -n --slurpfile gs "$TMP/gs_arr.json" --slurpfile gi "$TMP/gi_arr.json" \
        --slurpfile p "$TMP/profile.json" \
       '{geosite: ($gs[0] + ($p[0].DirectSites + $p[0].ProxySites + $p[0].BlockSites | map(sub("^geosite:";"")))),
         geoip:   ($gi[0] + ($p[0].DirectIp + $p[0].ProxyIp + $p[0].BlockIp | map(sub("^geoip:";""))))}' > "$TMP/tags.json"
    if python3 "$ROOT/tests/check_dat_tags.py" "$DAT_DIR" "$TMP/tags.json"; then
        ok "все теги конфигов и профиля существуют в geosite.dat/geoip.dat ($DAT_DIR)"
    else
        bad "в гео-базах отсутствуют нужные теги"
    fi
else
    skip "гео-базы не найдены (укажите GEO_DAT_DIR=/path/to/ru-routing-dat)"
fi

# ----------------------------------------------------------------------------
sect "T10. Отсутствие реальных секретов в скрипте"
if grep -E -q '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' "$SCRIPT"; then
    bad "в скрипте найден UUID-подобный литерал"
else
    ok "нет захардкоженных UUID (генерируются при установке)"
fi
if grep -E -q '(password|passwd|token|secret|api[_-]?key)[[:space:]]*=[[:space:]]*["'"'"'][A-Za-z0-9+/]{16,}' "$SCRIPT"; then
    bad "в скрипте найден секрет-подобный литерал"
else
    ok "нет захардкоженных паролей/токенов"
fi

# ----------------------------------------------------------------------------
sect "T11. Проверка конфигураций реальным ядром Xray (опционально)"
# XRAY_BIN=/path/to/xray — бинарник ядра (той же версии, что ставит скрипт: v26.11.9).
# GEO_DAT_DIR — каталог с geosite.dat/geoip.dat от Grimbird (клон ru-routing-dat).
XRAY_BIN="${XRAY_BIN:-}"
if [[ -z "$XRAY_BIN" ]] && command -v xray >/dev/null 2>&1; then XRAY_BIN="$(command -v xray)"; fi
if [[ -n "$XRAY_BIN" && -x "$XRAY_BIN" && -n "${DAT_DIR:-}" && -f "$DAT_DIR/geosite.dat" && -f "$DAT_DIR/geoip.dat" ]]; then
    CORE_OK=1
    for i in 0 1 2; do
        if XRAY_LOCATION_ASSET="$DAT_DIR" "$XRAY_BIN" -test -config "$TMP/c$i.json" >/dev/null 2>"$TMP/core$i.err"; then
            ok "xray -test клиентского конфига #$i с гео-базами Grimbird"
        else
            bad "xray -test конфига #$i провалился: $(head -c 400 "$TMP/core$i.err")"; CORE_OK=0
        fi
    done
    # серверный конфиг: подставляем фиктивные пути сертификатов для проверки парсинга
    mkdir -p "$TMP/cert"
    if command -v openssl >/dev/null 2>&1; then
        openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
            -keyout "$TMP/cert/privkey.pem" -out "$TMP/cert/fullchain.pem" \
            -days 1 -subj "/CN=example.com" >/dev/null 2>&1
        sed "s|/var/lib/xray/cert|$TMP/cert|g" "$TMP/server.json" > "$TMP/server_test.json"
        if XRAY_LOCATION_ASSET="$DAT_DIR" "$XRAY_BIN" -test -config "$TMP/server_test.json" >/dev/null 2>"$TMP/coresrv.err"; then
            ok "xray -test серверного config.json (с фиктивными сертификатами)"
        else
            bad "xray -test серверного конфига провалился: $(head -c 400 "$TMP/coresrv.err")"; CORE_OK=0
        fi
    else
        skip "openssl не найден — серверный конфиг не тестировался ядром"
    fi
else
    skip "xray-бинарник или гео-базы не найдены (XRAY_BIN=..., GEO_DAT_DIR=...)"
fi

# ----------------------------------------------------------------------------
sect "T12. Порт v165: ACME-блок содержит улучшения (HOME, перевыпуск, очистка, жёсткая проверка)"
for pat in 'export HOME=/root' 'openssl x509.*-checkhost' 'openssl x509.*-checkend 604800' 'Le_Domain=' 'rm -rf "\$HOME/.acme.sh' '\[ ! -s /var/lib/xray/cert/fullchain.pem \] \|\| \[ ! -s /var/lib/xray/cert/privkey.pem \]' ; do
    if grep -Eq "$pat" "$SCRIPT"; then ok "ACME: найден паттерн /$pat/"; else bad "ACME: отсутствует /$pat/"; fi
done

# ----------------------------------------------------------------------------
sect "T13. Согласованность метаданных (commit-иды и версия баннера)"
GC="$(sed -n 's/^GRIMBIRD_PINNED_COMMIT=\"\(.*\)\"$/\1/p' "$SCRIPT")"
GA="$(grep -oE 'Зафиксированный commit: `?[0-9a-f]{7,40}' "$ROOT/third_party/ATTRIBUTION.md" | grep -oE '[0-9a-f]{7,40}' | head -1)"
GR="$(grep -oE 'GrimbirdUsers/ru-routing-dat \| `[0-9a-f]{7,40}' "$ROOT/README.md" | grep -oE '[0-9a-f]{7,40}' | head -1)"
if [[ "$GC" == "$GA" && "$GC" == "$GR" ]]; then ok "Grimbird commit согласован: $GC"; else bad "Grimbird commit рассинхрон: script=$GC attr=$GA readme=$GR"; fi
if grep -q 'Версия: 165-grimbird-default' "$SCRIPT"; then ok "баннер версии = 165-grimbird-default"; else bad "баннер версии не 165"; fi
if grep -q 'f8dbf2c538a1fcf165b03e06a06a58ab88860b29' "$ROOT/third_party/ATTRIBUTION.md"; then ok "ATTRIBUTION cites autoXRAY f8dbf2c"; else bad "ATTRIBUTION всё ещё ссылается на старый autoXRAY commit"; fi

# ----------------------------------------------------------------------------
sect "T14. Инвариант: одна версия Xray в скрипте и тестах"
if grep -q 'v26.10.31' "$SCRIPT"; then bad "найдена устаревшая версия Xray v26.10.31"; else ok "устаревшая версия v26.10.31 отсутствует в скрипте"; fi
if grep -q 'v26.11.9' "$SCRIPT"; then ok "Xray v26.11.9 присутствует в скрипте"; else bad "Xray v26.11.9 отсутствует"; fi

# ----------------------------------------------------------------------------
echo
echo "ИТОГ: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
[[ "$FAIL" == "0" ]] || exit 1
echo "Все обязательные проверки пройдены."
