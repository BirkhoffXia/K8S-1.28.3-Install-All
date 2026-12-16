#!/usr/bin/env bash
# ============================================================
# 文件:06-验证脚本/check-credentials.sh
# 作用:逐个实测 README 第 6 章记录的凭据是否真的可用
#
# 为什么单独一个脚本:
#   很多组件不支持 Basic Auth,用 curl -u 会返回 401,
#   但那不代表密码错。本脚本用每个组件的"正确验证方式"。
#
# 用法:bash 06-验证脚本/check-credentials.sh
# ============================================================
set -uo pipefail

NODE_IP="192.168.40.132"
pass=0; fail=0; skip=0

ok()   { echo -e "  \033[32m✅ $1\033[0m"; pass=$((pass+1)); }
no()   { echo -e "  \033[31m❌ $1\033[0m"; fail=$((fail+1)); }
na()   { echo -e "  \033[33m⚠️  $1\033[0m"; skip=$((skip+1)); }
sect() { echo -e "\n\033[36m════ $1 ════\033[0m"; }

# ---------- Grafana ----------
sect "Grafana"
c=$(curl -s -o /dev/null -w '%{http_code}' -u 'admin:Grafana@2026' \
    "http://$NODE_IP:30300/api/datasources")
[ "$c" = "200" ] && ok "admin / Grafana@2026 (HTTP 200)" \
                 || no "admin / Grafana@2026 (HTTP $c)"

# ---------- ArgoCD(必须用 API 登录,不支持 Basic Auth)----------
sect "ArgoCD"
c=$(curl -sk -o /tmp/argocd_login.json -w '%{http_code}' -X POST \
    https://192.168.40.53/api/v1/session \
    -H 'Content-Type: application/json' \
    -d '{"username":"admin","password":"FlaXeqpVjf2p7ZZb"}')
[ "$c" = "200" ] && ok "admin / FlaXeqpVjf2p7ZZb (API 登录 HTTP 200,token 已获取)" \
                 || no "admin / FlaXeqpVjf2p7ZZb (HTTP $c)"

# ---------- GitLab ----------
sect "GitLab"
c=$(curl -s -o /dev/null -w '%{http_code}' \
    -H 'PRIVATE-TOKEN:glpat-argocd2026token' \
    "http://192.168.40.54/api/v4/user")
[ "$c" = "200" ] && ok "令牌 glpat-argocd2026token 有效(HTTP 200)" \
                 || no "令牌 glpat-argocd2026token (HTTP $c)"
# root 密码用 Web 表单验证(PAT 不校验密码)
python3 - "$NODE_IP" <<'PY'
import sys, re, json, urllib.request, urllib.parse, http.cookiejar
ip = sys.argv[1]
base = f"http://{ip}:30089".replace(":30089", "")  # 占位,下面重设
base = "http://192.168.40.54"
pw = "Xk9#pLm2$Vq7!Rt"
cj = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))
try:
    with op.open(base + "/users/sign_in", timeout=20) as r:
        html = r.read().decode("utf-8", "ignore")
    m = re.search(r'name="authenticity_token"[^>]*value="([^"]+)"', html)
    tok = m.group(1) if m else ""
    data = urllib.parse.urlencode({
        "authenticity_token": tok,
        "user[login]": "root",
        "user[password]": pw,
        "user[remember_me]": "0",
    }).encode()
    with op.open(urllib.request.Request(base + "/users/sign_in", data=data), timeout=20) as r:
        final = r.geturl()
    if "sign_in" in final:
        print("  \033[31m❌ root / Xk9#pLm2$Vq7!Rt 登录失败(Web 表单)\033[0m")
    else:
        with op.open(base + "/api/v4/user", timeout=20) as r2:
            u = json.loads(r2.read())
        print(f"  \033[32m✅ root / Xk9#pLm2$Vq7!Rt 登录成功(username={u.get('username')}, admin={u.get('is_admin')})\033[0m")
except Exception as e:
    print(f"  \033[33m⚠️  root 密码验证异常: {e}\033[0m")
PY

# ---------- Keycloak ----------
sect "Keycloak"
r=$(curl -s -X POST "http://$NODE_IP:30089/realms/master/protocol/openid-connect/token" \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    --data-urlencode 'grant_type=password' \
    --data-urlencode 'client_id=admin-cli' \
    --data-urlencode 'username=admin' \
    --data-urlencode 'password=Keycloak@2026')
case "$r" in
  *access_token*) ok "admin / Keycloak@2026 (取到 access_token)";;
  *)              no  "admin / Keycloak@2026 (返回: ${r:0:80})";;
esac

# ---------- PostgreSQL ----------
sect "PostgreSQL"
o=$(kubectl exec -n apps deploy/postgres -- \
    env PGPASSWORD='Pg@2026#Dev' psql -U appuser -d appdb -tAc 'SELECT 1' 2>/dev/null \
    | tr -d ' \n')
[ "$o" = "1" ] && ok "appuser / Pg@2026#Dev (SELECT 1 成功)" \
               || no "appuser / Pg@2026#Dev (返回: ${o:-空})"

# ---------- Secret 可读性 ----------
sect "Secret 可读性(名称与键是否正确)"
chk_secret() { # $1=ns $2=名称 $3=键
  if kubectl get secret "$2" -n "$1" >/dev/null 2>&1; then
    v=$(kubectl get secret "$2" -n "$1" -o jsonpath="{.data.$3}" 2>/dev/null | base64 -d 2>/dev/null)
    [ -n "$v" ] && ok "$1/$2 [$3] 可读(长度 ${#v})" \
                || no "$1/$2 存在但键 $3 为空(检查键名大小写)"
  else
    no "$1/$2 不存在"
  fi
}
chk_secret apps postgres-secret postgres-password
chk_secret apps keycloak-secret KEYCLOAK_ADMIN_PASSWORD
chk_secret monitoring grafana-admin admin-password
chk_secret argocd argocd-initial-admin-secret password

# ---------- 已知无 Secret 的组件 ----------
sect "无 Secret 的组件(预期失败,不算错误)"
na "Jenkins:无 Secret/无 JCasC,密码只能部署时记录(见 README 4.11)"
cnt=$(kubectl get secrets -n gitlab --no-headers 2>/dev/null | wc -l)
na "GitLab:命名空间 Secret 数=$cnt,root 密码不在集群里(见 README 6.4)"

# ---------- 汇总 ----------
echo ""
echo "════════════════════════════════════════"
echo -e "  通过 $pass   失败 $fail   跳过 $skip"
echo "════════════════════════════════════════"
[ "$fail" -eq 0 ] && echo "🎉 所有可验证的凭据均有效" && exit 0
echo "⚠️  有 $fail 项失败,请对照 README 第 6 章"
exit 1
