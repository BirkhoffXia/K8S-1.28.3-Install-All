#!/usr/bin/env bash
# ============================================================
# 文件:06-验证脚本/deploy-all.sh
# 作用:按正确顺序一键部署全部组件
# 用法:
#   bash 06-验证脚本/deploy-all.sh           # 全部部署
#   bash 06-验证脚本/deploy-all.sh base      # 只部署底座
#   bash 06-验证脚本/deploy-all.sh obs       # 只部署可观测性
#   bash 06-验证脚本/deploy-all.sh app       # 只部署应用
#   bash 06-验证脚本/deploy-all.sh devops    # 只部署 DevOps
# ============================================================
set -uo pipefail

KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-all}"

log()  { echo -e "\n\033[36m▶ $1\033[0m"; }
done_() { echo -e "\033[32m  ✓ $1\033[0m"; }

wait_pods() {
  local ns="$1" label="$2" timeout="${3:-120}"
  echo "  等待 $ns/$label 就绪(最多 ${timeout}s)..."
  kubectl wait --for=condition=Ready pod -l "$label" -n "$ns" --timeout="${timeout}s" 2>/dev/null \
    && done_ "$label Ready" || echo "  ⚠️  $label 未在 ${timeout}s 内就绪,请 kubectl get pods -n $ns 检查"
}

# ---------- 00 命名空间(所有部署的前提)----------
if [ "$TARGET" = "all" ] || [ "$TARGET" = "base" ]; then
  log "00 创建命名空间"
  kubectl apply -f "$KIT_DIR/00-命名空间/namespaces.yaml"
  done_ "命名空间就绪"

  log "01 底座: MetalLB 地址池"
  kubectl apply -f "$KIT_DIR/01-底座/01-metallb-ipaddresspool.yaml" 2>/dev/null \
    && done_ "MetalLB 配置已应用" \
    || echo "  ⚠️  MetalLB CRD 不存在,请先安装 MetalLB(见 README 第 3 章)"
fi

# ---------- 02 可观测性(顺序很重要:先存储层再采集层)----------
if [ "$TARGET" = "all" ] || [ "$TARGET" = "obs" ]; then
  log "02-1 部署 Jaeger(链路存储 + UI)"
  kubectl apply -f "$KIT_DIR/02-可观测性/02-jaeger.yaml"
  wait_pods monitoring app=jaeger 120

  log "02-2 部署 Loki(日志存储)"
  kubectl apply -f "$KIT_DIR/02-可观测性/03-loki.yaml"
  wait_pods monitoring app=loki 180

  log "02-3 部署 OTel Collector(采集器,会连 Jaeger 与 Loki)"
  kubectl apply -f "$KIT_DIR/02-可观测性/01-otel-collector.yaml"
  wait_pods monitoring app=otel-collector 120

  log "02-4 注册 Grafana 数据源(自动被 sidecar 发现)"
  kubectl apply -f "$KIT_DIR/02-可观测性/04-grafana-datasource.yaml"
  done_ "数据源已注册(等待 Grafana 侧车同步约 10s)"
fi

# ---------- 03 应用(有依赖顺序:先数据库)----------
if [ "$TARGET" = "all" ] || [ "$TARGET" = "app" ]; then
  log "03-1 部署 PostgreSQL(其他应用的数据库)"
  kubectl apply -f "$KIT_DIR/03-应用/01-postgres.yaml"
  wait_pods apps app=postgres 180

  log "03-2 部署 Nginx"
  kubectl apply -f "$KIT_DIR/03-应用/02-nginx.yaml"
  wait_pods apps app=nginx 120

  log "03-3 部署 Keycloak(依赖 PostgreSQL)"
  kubectl apply -f "$KIT_DIR/03-应用/03-keycloak.yaml"
  wait_pods apps app=keycloak 240

  log "03-4 部署 Jenkins"
  kubectl apply -f "$KIT_DIR/03-应用/04-jenkins.yaml"
  wait_pods apps app=jenkins 300

  log "03-5 部署 hello-otel(OTel 演示应用)"
  kubectl apply -f "$KIT_DIR/03-应用/05-hello-otel.yaml"
  wait_pods helloworld app=hello-otel 180
fi

# ---------- 04 DevOps ----------
if [ "$TARGET" = "all" ] || [ "$TARGET" = "devops" ]; then
  log "04-1 Tekton GitOps 流水线(Task + Pipeline)"
  kubectl apply -f "$KIT_DIR/04-DevOps/01-tekton-gitops-loop.yaml" 2>/dev/null \
    && done_ "Tekton 资源已创建" \
    || echo "  ⚠️  Tekton CRD 不存在,请先安装 Tekton(见 README 第 5 章)"

  log "04-2 ArgoCD Application"
  kubectl apply -f "$KIT_DIR/04-DevOps/02-argocd-application.yaml" 2>/dev/null \
    && done_ "ArgoCD 应用已创建" \
    || echo "  ⚠️  ArgoCD CRD 不存在,请先安装 ArgoCD"

  log "04-3 示例应用(GitOps 管理的 nginx)"
  kubectl apply -f "$KIT_DIR/05-示例/gitops-demo-app.yaml"
  done_ "示例应用已创建"
fi

echo ""
echo "════════════════════════════════════════"
echo "  部署完成,请依次执行验证:"
echo "    bash 06-验证脚本/test-all.sh            # 26 项功能测试"
echo "    bash 06-验证脚本/check-credentials.sh   # 凭据可用性实测"
echo "════════════════════════════════════════"
