#!/usr/bin/env bash
# ============================================================
# 文件:06-验证脚本/test-all.sh
# 作用:一键跑完 38 个测试用例中的"可自动化"部分
# 用法:bash 06-验证脚本/test-all.sh
# 说明:每条前面有编号(对应手册 TC-xx),输出 ✅ 或 ❌
# ============================================================

NODE_IP="${NODE_IP:-192.168.40.132}"
GRAFANA_USER="${GRAFANA_USER:-admin}"
GRAFANA_PASS="${GRAFANA_PASS:-Grafana@2026}"

PASS=0
FAIL=0

ok()   { echo -e "  \033[32m✅ $1\033[0m"; PASS=$((PASS+1)); }
bad()  { echo -e "  \033[31m❌ $1\033[0m"; FAIL=$((FAIL+1)); }
sect() { echo ""; echo "════════ $1 ════════"; }

http() { curl -s -o /dev/null -m 8 -w '%{http_code}' "$1" 2>/dev/null; }

# ---------- 底座 ----------
sect "底座组件"

# TC-01 Cilium
n=$(kubectl get pods -n kube-system -l k8s-app=cilium --no-headers 2>/dev/null | grep -c Running)
[ "$n" -ge 3 ] && ok "TC-01 Cilium 运行中($n 个)" || bad "TC-01 Cilium 异常($n 个)"

# TC-02 MetalLB VIP
n=$(kubectl get svc -A --no-headers 2>/dev/null | awk '$3=="LoadBalancer" && $5!="<none>"' | wc -l)
[ "$n" -ge 5 ] && ok "TC-02 LoadBalancer 已分配 VIP($n 个)" || bad "TC-02 VIP 不足($n 个)"

# TC-04 CoreDNS
n=$(kubectl get pods -n kube-system -l k8s-app=kube-dns --no-headers 2>/dev/null | grep -c Running)
[ "$n" -ge 1 ] && ok "TC-04 CoreDNS 运行中($n 个)" || bad "TC-04 CoreDNS 异常"

# TC-05 PVC
unbound=$(kubectl get pvc -A --no-headers 2>/dev/null | awk '$3!="Bound"' | wc -l)
[ "$unbound" -eq 0 ] && ok "TC-05 所有 PVC 已 Bound" || bad "TC-05 有 $unbound 个 PVC 未绑定"

# ---------- 可观测性 ----------
sect "可观测性"

# TC-06 Prometheus 就绪
code=$(http "http://$NODE_IP:30090/-/ready")
[ "$code" = "200" ] && ok "TC-06 Prometheus 就绪" || bad "TC-06 Prometheus 异常(HTTP $code)"

# TC-07 Prometheus 有指标
r=$(curl -s -m 8 "http://$NODE_IP:30090/api/v1/query" --data-urlencode 'query=up' 2>/dev/null | grep -c '"value"')
[ "$r" -gt 0 ] && ok "TC-07 Prometheus 有指标数据" || bad "TC-07 Prometheus 无指标"

# TC-09 Grafana 登录 + 数据源
code=$(curl -s -o /dev/null -m 8 -w '%{http_code}' -u "$GRAFANA_USER:$GRAFANA_PASS" "http://$NODE_IP:30300/api/datasources")
[ "$code" = "200" ] && ok "TC-09 Grafana 登录成功" || bad "TC-09 Grafana 登录失败(HTTP $code)"

ds=$(curl -s -m 8 -u "$GRAFANA_USER:$GRAFANA_PASS" "http://$NODE_IP:30300/api/datasources" 2>/dev/null | grep -o '"type":"[a-z]*"' | sort -u | tr '\n' ' ')
echo "     数据源: $ds"
echo "$ds" | grep -q loki && ok "TC-09b Loki 数据源存在" || bad "TC-09b 缺少 Loki 数据源"

# TC-14 Loki 就绪
code=$(http "http://$NODE_IP:31000/ready")
[ "$code" = "200" ] && ok "TC-14 Loki 就绪" || bad "TC-14 Loki 异常(HTTP $code)"

# TC-15 Loki 有服务名
r=$(curl -s -m 8 "http://$NODE_IP:31000/loki/api/v1/label/service_name/values" 2>/dev/null)
echo "$r" | grep -q 'hello-otel' && ok "TC-15 Loki 已收到 hello-otel 日志" || bad "TC-15 Loki 无 hello-otel 日志"

# TC-17 Jaeger
code=$(http "http://$NODE_IP:31686/")
[ "$code" = "200" ] && ok "TC-17 Jaeger UI 可访问" || bad "TC-17 Jaeger 异常(HTTP $code)"

r=$(curl -s -m 8 "http://$NODE_IP:31686/api/services" 2>/dev/null)
echo "$r" | grep -q 'hello-otel' && ok "TC-17b Jaeger 已收到 hello-otel 链路" || bad "TC-17b Jaeger 无 hello-otel"

# TC-20 Collector
n=$(kubectl logs -n monitoring -l app=otel-collector --tail=200 2>/dev/null | grep -cE 'data_type": "(traces|metrics|logs)"')
[ "$n" -gt 0 ] && ok "TC-20 Collector 正在处理数据($n 条)" || bad "TC-20 Collector 无数据"

# ---------- DevOps ----------
sect "DevOps 平台"

# TC-22 GitLab
code=$(http "http://192.168.40.54/users/sign_in")
[ "$code" = "200" ] && ok "TC-22 GitLab 可访问" || bad "TC-22 GitLab 异常(HTTP $code)"

# TC-24 ArgoCD
code=$(curl -sk -o /dev/null -m 8 -w '%{http_code}' "https://192.168.40.53")
[ "$code" = "200" ] && ok "TC-24 ArgoCD 可访问" || bad "TC-24 ArgoCD 异常(HTTP $code)"

r=$(kubectl get application -n argocd --no-headers 2>/dev/null | grep -c Synced)
[ "$r" -ge 1 ] && ok "TC-24b 有 $r 个应用 Synced" || bad "TC-24b 无已同步应用"

# TC-26 Tekton
code=$(http "http://$NODE_IP:30097")
[ "$code" = "200" ] && ok "TC-26 Tekton Dashboard 可访问" || bad "TC-26 Tekton 异常(HTTP $code)"

r=$(kubectl get pipelinerun -n tekton-pipelines --no-headers 2>/dev/null | grep -c True)
[ "$r" -ge 1 ] && ok "TC-26b 有 $r 次成功流水线" || bad "TC-26b 无成功流水线"

# TC-28 Jenkins
code=$(http "http://$NODE_IP:30088/login")
[ "$code" = "200" ] && ok "TC-28 Jenkins 可访问" || bad "TC-28 Jenkins 异常(HTTP $code)"

# ---------- Istio ----------
sect "服务网格"

lab=$(kubectl get ns apps -o jsonpath='{.metadata.labels.istio-injection}' 2>/dev/null)
[ "$lab" = "enabled" ] && ok "TC-30 apps 命名空间开启注入" || bad "TC-30 apps 未开启注入"

n=$(kubectl get pod -n apps -l app=nginx -o jsonpath='{.items[0].spec.containers[*].name}' 2>/dev/null | grep -c istio-proxy)
[ "$n" -ge 1 ] && ok "TC-30b nginx Pod 有 istio-proxy" || bad "TC-30b 无 sidecar"

# 说明:未配置 VirtualService 时网关 80 端口不监听(连不上属正常)
#       这里检查网关的就绪端口 15021
code=$(http "http://192.168.40.55:15021/healthz/ready")
[ "$code" = "200" ] && ok "TC-31 Istio 网关就绪(15021 healthz OK)" || bad "TC-31 网关异常(HTTP $code)"
g=$(kubectl get gateway -A --no-headers 2>/dev/null | wc -l)
echo "     已配置 Gateway 数: $g (为 0 时访问 :80 返回 000 属正常)"

# ---------- 应用 ----------
sect "应用与中间件"

# TC-33 Keycloak
code=$(http "http://$NODE_IP:30089/realms/master")
[ "$code" = "200" ] && ok "TC-33 Keycloak 可访问" || bad "TC-33 Keycloak 异常(HTTP $code)"

# TC-35 PostgreSQL
r=$(kubectl exec -n apps deploy/postgres -- psql -U appuser -d appdb -tAc 'SELECT 1' 2>/dev/null | tr -d ' ')
[ "$r" = "1" ] && ok "TC-35 PostgreSQL 可连接" || bad "TC-35 PostgreSQL 异常"

# TC-37 Nginx
code=$(http "http://$NODE_IP:30080")
[ "$code" = "200" ] && ok "TC-37 Nginx 可访问" || bad "TC-37 Nginx 异常(HTTP $code)"

# TC-38 hello-otel
body=$(curl -s -m 8 "http://$NODE_IP:30180/hello" 2>/dev/null)
echo "$body" | grep -qi 'hello' && ok "TC-38 hello-otel 可访问" || bad "TC-38 hello-otel 异常"

# ---------- 汇总 ----------
echo ""
echo "════════════════════════════════════"
echo "  通过: $PASS    失败: $FAIL"
echo "════════════════════════════════════"
[ "$FAIL" -eq 0 ] && echo "🎉 全部通过!" || echo "⚠️  有失败项,请对照手册排查"
exit 0
