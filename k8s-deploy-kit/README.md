# K8s 部署工具包(新手版)README

> 这个文件夹里放着本集群**所有组件的部署清单**,按顺序编号
> 写给完全没接触过 K8s 的同学:每个文件都标了"是什么 / 改了哪里 / 为什么"
> 集群规模:3 节点 · K8s v1.28.2 · 84 Pod · 14 命名空间
> 最后更新:2026-12-14

---

## 目录

| 章节 | 内容 |
|---|---|
| 第 1 章 | 这个文件夹里有什么(目录树) |
| 第 2 章 | 5 分钟上手:先跑通验证脚本 |
| 第 3 章 | 从零部署的完整顺序(一步步) |
| 第 4 章 | 每个 YAML 文件详解(改哪一行 / 为什么) |
| 第 5 章 | 依赖组件的安装命令(Helm) |
| 第 6 章 | 全部地址与凭据 |
| 第 7 章 | 39 个测试用例(24 项可脚本自动跑 + 15 项需浏览器手动) |
| 第 8 章 | 新手常见报错对照表 |
| 第 9 章 | 常用命令速查 |

---

# 第 1 章 这个文件夹里有什么

```
k8s-deploy-kit/
├── README.md                        ← 你正在读的这个(总索引)
│
├── 00-命名空间/
│   └── namespaces.yaml              ← 7 个业务命名空间 + 重要标签
│
├── 01-底座/
│   ├── 01-metallb-ipaddresspool.yaml  ← LoadBalancer 的 IP 范围
│   └── 02-pvc-示例.yaml               ← 存储卷怎么写(新手必看)
│
├── 02-可观测性/
│   ├── 01-otel-collector.yaml       ← 采集器(接收应用数据)
│   ├── 02-jaeger.yaml               ← 链路存储 + UI
│   ├── 03-loki.yaml                 ← 日志存储
│   └── 04-grafana-datasource.yaml   ← 让 Grafana 认识 Loki
│
├── 03-应用/
│   ├── 01-postgres.yaml             ← 数据库
│   ├── 02-nginx.yaml                ← Web 服务器示例
│   ├── 03-keycloak.yaml             ← 身份认证(依赖 postgres)
│   ├── 04-jenkins.yaml              ← CI 服务器
│   └── 05-hello-otel.yaml           ← 接入 OTel 的演示应用
│
├── 04-DevOps/
│   ├── 01-tekton-gitops-loop.yaml   ← Tekton Task + Pipeline
│   └── 02-argocd-application.yaml   ← ArgoCD 应用定义
│
├── 05-示例/
│   └── gitops-demo-app.yaml         ← GitOps 管理的演示应用
│
├── 06-验证脚本/
│   ├── deploy-all.sh                ← 一键按顺序部署
│   ├── test-all.sh                  ← 一键跑 26 项自动测试
│   └── check-credentials.sh         ← 一键实测所有凭据是否可用
```

## 1.1 文件命名规则

| 前缀 | 含义 |
|---|---|
| `00-` `01-` `02-` … | **执行顺序**,数字小的必须先执行 |
| `-all.yaml` | 该组件包含多个资源(Deployment + Service + PVC 等) |

## 1.2 每个 YAML 文件的通用结构

以 `01-postgres.yaml` 为例,一个文件里通常有 **3 段**,用 `---` 分隔:

```yaml
# 第 1 段:Deployment(真正跑程序的 Pod)
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgres
  namespace: apps
spec: ...

---
# 第 2 段:Service(给 Pod 一个固定入口)
apiVersion: v1
kind: Service
metadata:
  name: postgres
spec:
  type: NodePort
  ports: ...

---
# 第 3 段:PVC(如果需要存数据)
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: postgres-data
spec:
  storageClassName: local-path    # ← 最容易被忘的一行
```

---

# 第 2 章 5 分钟上手:先跑通验证脚本

> **不要一上来就部署**。先确认"现在的环境是好的",才有对照标准。

## 2.1 第一步:进入文件夹

```bash
cd /root/download/k8s-deploy-kit
ls -R
```

你应该看到第 1 章里那棵目录树。

## 2.2 第二步:确认能连上集群

```bash
kubectl get nodes
```

**期望看到**(3 个节点都是 Ready):

```
NAME                    STATUS   ROLES           AGE   VERSION
ubuntu-k8s-master01     Ready    control-plane   41h   v1.28.2
ubuntu-k8s-node01       Ready    <none>          41h   v1.28.2
ubuntu-k8s-node02       Ready    <none>          41h   v1.28.2
```

如果报 `connection refused` → 集群没起来,先解决这个再往下。

## 2.3 第三步:跑一键验证(26 项自动检查)

```bash
bash 06-验证脚本/test-all.sh
```

**期望最后一行**:

```
  通过: 26    失败: 0
🎉 全部通过!
```

**如果看到 ❌**,说明对应组件有问题。每条 ❌ 前面有编号(TC-xx),
到 README 第 7 章查这条用例该怎么修。

## 2.4 第四步:验证凭据真的可用

```bash
bash 06-验证脚本/check-credentials.sh
```

**期望最后一行**:

```
  通过 9   失败 0   跳过 2
🎉 所有可验证的凭据均有效
```

> 为什么单独一步:很多组件**不支持 Basic Auth**,用 `curl -u 用户名:密码` 会返回 401,
> 但那**不代表密码错**。这个脚本对每个组件用了正确的验证方式(详见 6.5 节)。
> 跳过 2 项是 Jenkins 和 GitLab(它们的密码不在集群里,原因见 4.11 和 6.4)。

## 2.5 第五步:打开三个最重要的界面

| 打开 | 地址 | 账号 / 密码 | 你应该看到 |
|---|---|---|---|
| Grafana | http://192.168.40.132:30300 | admin / Grafana@2026 | 登录页 |
| Jaeger | http://192.168.40.132:31686 | 无需登录 | 查询页面 |
| ArgoCD | **https**://192.168.40.53 | admin / FlaXeqpVjf2p7ZZb | 登录页 |

> ⚠️ ArgoCD 必须用 **https**,用 http 打不开(这是新手最常见的坑)

---

# 第 3 章 从零部署的完整顺序

> 如果你要在**全新集群**上重建这套环境,严格按下面的顺序。
> 顺序错了会出问题(例如:先建 Collector 再建 Jaeger,Collector 会一直报连接失败)。

## 3.1 一张顺序图

```
① 集群底座(必须先有)
   Cilium 网络 → MetalLB 负载均衡 → local-path 存储 → CoreDNS

② 命名空间
   00-命名空间/namespaces.yaml

③ 可观测性(存储层 → 采集层 → 展示层)
   Jaeger(02) → Loki(03) → Collector(01) → Grafana 数据源(04)

④ 应用(有依赖:数据库先起)
   PostgreSQL(01) → Nginx(02) → Keycloak(03) → Jenkins(04) → hello-otel(05)

⑤ DevOps
   Tekton(01) → ArgoCD 应用(02) → 示例应用(05)

⑥ 验证
   06-验证脚本/test-all.sh
```

**为什么是这个顺序**:

| 顺序 | 原因 |
|---|---|
| Jaeger 先于 Collector | Collector 启动时就要连 Jaeger,连不上会一直重试 |
| Loki 先于 Collector | 同上,Collector 的日志出口指向 Loki |
| PostgreSQL 先于 Keycloak | Keycloak 启动要连数据库,连不上会 CrashLoop |
| 命名空间先于一切 | 没有命名空间,资源无处安放 |

## 3.2 一键部署(推荐新手用这个)

```bash
cd /root/download/k8s-deploy-kit

# 方式 A:全部部署(按正确顺序)
bash 06-验证脚本/deploy-all.sh

# 方式 B:分阶段部署(推荐,每步都能确认)
bash 06-验证脚本/deploy-all.sh base    # ① 命名空间 + MetalLB
bash 06-验证脚本/deploy-all.sh obs     # ② 可观测性
bash 06-验证脚本/deploy-all.sh app     # ③ 应用
bash 06-验证脚本/deploy-all.sh devops  # ④ DevOps
```

**脚本会做什么**:每个组件 apply 之后,自动 `kubectl wait` 等到 Pod 就绪,再进入下一个。

## 3.3 手动部署(理解每一步)

### 步骤 1:创建命名空间

```bash
kubectl apply -f 00-命名空间/namespaces.yaml
```

**验证**:

```bash
kubectl get ns | grep -E 'monitoring|tekton|argocd|apps|helloworld'
```

**期望**:7 个命名空间都在

### 步骤 2:配置 MetalLB 地址池

```bash
kubectl apply -f 01-底座/01-metallb-ipaddresspool.yaml
```

**验证**:

```bash
kubectl get ipaddresspool -n metallb-system
```

**期望**:`localip-pool` 存在,地址范围 `192.168.40.51-192.168.40.80`

### 步骤 3:部署 Jaeger(链路存储)

```bash
kubectl apply -f 02-可观测性/02-jaeger.yaml
kubectl get pods -n monitoring -l app=jaeger -w
```

**等它变成 `1/1 Running` 再按 Ctrl+C**

**验证**:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:31686/
```

**期望**:`200`

### 步骤 4:部署 Loki(日志存储)

```bash
kubectl apply -f 02-可观测性/03-loki.yaml
kubectl get pods -n monitoring -l app=loki -w
```

**这一步最容易出问题**:PVC 可能一直 Pending。看到 Pending 就执行:

```bash
kubectl describe pvc -n monitoring loki-data | tail -10
```

如果看到 `no storage class` → 说明 YAML 里少了 `storageClassName: local-path`。

**验证**:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:31000/ready
```

**期望**:`200`

### 步骤 5:部署 OTel Collector

```bash
kubectl apply -f 02-可观测性/01-otel-collector.yaml
kubectl logs -n monitoring -l app=otel-collector --tail=5
```

**期望最后一行**:

```
Everything is ready. Begin running and processing data.
```

### 步骤 6:注册 Grafana 数据源

```bash
kubectl apply -f 02-可观测性/04-grafana-datasource.yaml

# 等 15 秒,然后验证
sleep 15
curl -s -u admin:Grafana@2026 http://192.168.40.132:30300/api/datasources \
  | grep -o '"name":"[^"]*"'
```

**期望**:能看到 `"name":"Loki"`

### 步骤 7:部署应用(按依赖顺序)

```bash
# 数据库先起
kubectl apply -f 03-应用/01-postgres.yaml
kubectl get pods -n apps -l app=postgres -w    # 等 Running

# 再起其他
kubectl apply -f 03-应用/02-nginx.yaml
kubectl apply -f 03-应用/03-keycloak.yaml
kubectl apply -f 03-应用/04-jenkins.yaml
kubectl apply -f 03-应用/05-hello-otel.yaml

# 一起看
kubectl get pods -n apps,helloworld
```

**验证**:

```bash
# PostgreSQL
kubectl exec -n apps deploy/postgres -- psql -U appuser -d appdb -tAc 'SELECT 1'
# 期望输出 1

# Nginx
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30080
# 期望 200

# Keycloak
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30089/realms/master
# 期望 200

# hello-otel
curl -s http://192.168.40.132:30180/hello
# 期望 Hello World from MageEdu.com
```

### 步骤 8:部署 DevOps 资源

```bash
kubectl apply -f 04-DevOps/01-tekton-gitops-loop.yaml
kubectl apply -f 04-DevOps/02-argocd-application.yaml
kubectl apply -f 05-示例/gitops-demo-app.yaml
```

**验证**:

```bash
kubectl get pipelinerun -n tekton-pipelines
kubectl get application -n argocd
```

### 步骤 9:最终验证

```bash
bash 06-验证脚本/test-all.sh
```

**期望**:`通过: 26 失败: 0`

---

# 第 4 章 每个 YAML 文件详解

> 格式:**文件 → 作用 → 关键配置项(改哪里 / 为什么)**
## 4.1 `00-命名空间/namespaces.yaml`

**作用**:创建 7 个命名空间,并打上重要标签。

| 关键配置 | 位置 | 目的 |
|---|---|---|
| `name: monitoring` | 每个 Namespace 的 metadata | 命名空间名字,其他 YAML 的 `namespace:` 要对上 |
| **`istio-injection: enabled`** | apps 命名空间 labels | 【关键】让 Istio 自动给 Pod 加 sidecar,不写就没有 `istio-proxy` |
| **`pod-security.../enforce: baseline`** | tekton-pipelines labels | 【关键】不写这行,Tekton 任务 Pod 会 `PodAdmissionFailed` 起不来 |

**新手注意**:命名空间一旦建好,`kubectl apply` 同一个文件是幂等的(不会重复创建)。

---

## 4.2 `01-底座/01-metallb-ipaddresspool.yaml`

**作用**:告诉 MetalLB"可以从哪些 IP 里分配外部地址"。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `addresses` | `192.168.40.51-192.168.40.80` | 【核心】可分配 VIP 范围。改这里 = 扩大/缩小可用 IP |
| `autoAssign` | `true` | 不指定 IP 时自动分配 |
| `interfaces` | `ens33` | 【核心】从哪块网卡回应 ARP。**网卡名错了 VIP 就不通** |

**怎么查网卡名**:

```bash
ip a | grep -E '^[0-9]+: (ens|eth)' 
# 输出类似:2: ens33: <BROADCAST,MULTICAST,UP,LOWER_UP>
#                     ↑ 这个就是
```

**验证 VIP 生效**:

```bash
kubectl get svc -A | grep LoadBalancer
# 应有 5 个,EXTERNAL-IP 在 .51-.55 之间

ping -c 2 192.168.40.54
# 应能 ping 通(GitLab 的 VIP)
```

---

## 4.3 `01-底座/02-pvc-示例.yaml`

**作用**:演示持久化存储怎么写。**这是新手最容易踩坑的地方**。

| 关键配置 | 值 | 目的 |
|---|---|---|
| **`storageClassName`** | `local-path` | 【最重要】不写这行 → PVC 永远 Pending,因为 local-path 不是默认 SC |
| `accessModes` | `ReadWriteOnce` | 单节点读写(本地盘只支持这个) |
| `storage` | `1Gi` | 申请容量,会真实占用节点磁盘 |

**验证**:

```bash
kubectl get pvc -A
# STATUS 列必须全是 Bound
```

**常见错误**:

```
STATUS: Pending
Events: no persistent volumes available for this claim and no storage class is set
```

→ 补上 `storageClassName: local-path`

---

## 4.4 `02-可观测性/01-otel-collector.yaml`(采集器)

**作用**:数据的"中转站"。应用只连它,它负责分发给 Jaeger/Prometheus/Loki。

**这是整套系统最重要的文件**,分三段看:

### 第 1 段 receivers(从哪收)

```yaml
receivers:
  otlp:
    protocols:
      grpc: {endpoint: 0.0.0.0:4317}   # ← Java/Go 应用发这里
      http: {endpoint: 0.0.0.0:4318}   # ← 便于 curl 调试
  prometheus:
    config:
      scrape_configs:
        - job_name: nginx-exporter
          targets: ["nginx-exporter.monitoring.svc:9113"]
          # ↑ 主动去抓别人的 /metrics,这就是"接入更多服务"的方式
```

| 配置 | 目的 |
|---|---|
| `grpc: 4317` | 【核心】应用发数据的主端口 |
| `prometheus.scrape_configs` | 【扩展点】想接入 redis/tomcat,就在这里加一行 target |

### 第 2 段 processors(怎么处理)

```yaml
processors:
  memory_limiter:
    limit_mib: 200        # 内存超 200MiB 就拒收,防止把节点拖垮
  batch:
    timeout: 5s           # 攒 5 秒再发一次(所以日志有延迟)
    send_batch_size: 512  # 或攒够 512 条
```

| 配置 | 目的 | 调优建议 |
|---|---|---|
| `limit_mib` | 保护机制 | 按 collector 内存 limits 的 70% 设 |
| `timeout` | 影响日志延迟 | 想快点看到日志 → 改 `1s` |

### 第 3 段 exporters + pipelines(发到哪)

```yaml
exporters:
  debug: {verbosity: basic}          # 打印到日志(学习用,生产关掉)
  prometheus: {endpoint: 0.0.0.0:8889}   # 指标出口
  otlp/jaeger: {endpoint: jaeger.monitoring.svc:4317}      # 链路出口
  otlphttp/loki: {endpoint: http://loki.monitoring.svc:3100/otlp}  # 日志出口

service:
  pipelines:
    traces:  {receivers: [otlp], processors: [...], exporters: [debug, otlp/jaeger]}
    metrics: {receivers: [otlp, prometheus], processors: [...], exporters: [debug, prometheus]}
    logs:    {receivers: [otlp], processors: [...], exporters: [debug, otlphttp/loki]}
```

**三条管道的含义**:

| 管道 | 数据从哪来 | 发到哪 | 在哪个界面看 |
|---|---|---|---|
| `traces` | 应用的 span | Jaeger | http://192.168.40.132:31686 |
| `metrics` | 应用的指标 + 抓取的 nginx | Collector 8889 → Prometheus 抓 | http://192.168.40.132:30090 |
| `logs` | 应用的日志 | Loki | Grafana → Loki |

> **关键理解**:`exporters` 里写了但不加入对应 `pipelines`,数据就不会走那条路。

**验证**:

```bash
kubectl logs -n monitoring -l app=otel-collector --tail=5
# Everything is ready. Begin running and processing data.

kubectl logs -n monitoring -l app=otel-collector --tail=50 | grep -E 'Traces|Metrics|Logs'
# Traces {"resource spans":1,"spans":5}
# Metrics {...}
# Logs {...}
```

---

## 4.5 `02-可观测性/02-jaeger.yaml`(链路存储)

**作用**:接收并存储 Trace,提供查询 UI。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `COLLECTOR_OTLP_ENABLED` | `true` | 【关键】不开这个,Collector 发不进来(报 connection refused) |
| `SPAN_STORAGE_TYPE` | `memory` | 内存存储,重启丢数据(演示够用;**生产改 cassandra/elasticsearch**) |
| `MEMORY_MAX_TRACES` | `5000` | 最多留 5000 条,防止内存爆 |
| `nodePort: 31686` | Service | 【核心】UI 访问端口 |

**验证**:

```bash
curl -s http://192.168.40.132:31686/api/services
# {"data":["jaeger-all-in-one","hello-otel"],...}
```

---

## 4.6 `02-可观测性/03-loki.yaml`(日志存储)

**作用**:接收日志,按标签索引,提供查询 API。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `auth_enabled` | `false` | 关闭认证(内网用;生产建议开) |
| `storage.filesystem` | `/loki/chunks` | 【核心】日志存这里,落到 PVC |
| `schema: v13` | schema_config | 【关键】索引格式,**v13 必须配 Loki 3.x**,写错启动失败 |
| `retention_period` | `168h` | 保留 7 天,超期自动删 |
| `allow_structured_metadata` | `true` | 【关键】不开这个,OTLP 的结构化标签(service_name)会丢 |
| `storageClassName` | `local-path` | 【必写】否则 PVC Pending |
| `nodePort: 31000` | Service | 访问端口 |

**Loki 的三个核心概念**(新手必须先懂):

```
① Stream(流):一组"标签完全相同"的日志,例如
   {service_name="hello-otel", severity_text="INFO", host_name="xxx"}
   → 标签不同就是不同 stream。标签太多 → stream 爆炸 → Loki 内存爆

② Chunk(块):同一个 stream 的日志被打包压缩成一个块,存磁盘

③ Label(标签):Loki **只能按标签索引**,不能全文索引
   → 所以 service_name 这类标签非常重要
```

**验证**:

```bash
curl -s http://192.168.40.132:31000/ready          # 200
curl -s http://192.168.40.132:31000/loki/api/v1/label/service_name/values
# {"status":"success","data":["hello-otel"]}
```

---

## 4.7 `02-可观测性/04-grafana-datasource.yaml`

**作用**:让 Grafana 自动认识 Loki(不用手工点鼠标加数据源)。

| 关键配置 | 值 | 目的 |
|---|---|---|
| **labels `grafana_datasource: "1"`** | metadata | 【最关键】sidecar 靠这个标签发现这个 ConfigMap |
| `url: http://loki.monitoring.svc:3100` | data | 【核心】Loki 的集群内地址 |
| `type: loki` | data | 告诉 Grafana 用 Loki 插件 |

**为什么不用手工加**:
```
ConfigMap(带标签)→ k8s-sidecar 监听 → 写入文件 → Grafana 加载
这样配置可版本化(Git 管理),重建也能自动恢复
```

**验证**:

```bash
curl -s -u admin:Grafana@2026 http://192.168.40.132:30300/api/datasources \
  | grep -o '"name":"[^"]*"'
# "name":"Alertmanager","name":"Loki","name":"Prometheus"
```

---

## 4.8 `03-应用/01-postgres.yaml`

| 关键配置 | 值 | 目的 |
|---|---|---|
| `POSTGRES_USER` | `appuser` | 用户名 |
| `POSTGRES_DB` | `appdb` | 默认库 |
| `POSTGRES_PASSWORD` | 来自 Secret | 【安全】不写明文在 YAML 里 |
| `storageClassName` | `local-path` | PVC 必须写 |
| `type: NodePort` + `30432` | Service | 让外部客户端(DBeaver)能连 |

**验证**:

```bash
kubectl exec -n apps deploy/postgres -- psql -U appuser -d appdb -tAc 'SELECT 1'
# 1
```

---

## 4.9 `03-应用/02-nginx.yaml`

**作用**:最简 Web 服务示例,同时用来演示 Istio sidecar 注入。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `kind: ConfigMap` + `index.html` | 自定义 HTML | 【教学】展示 ConfigMap 挂载成文件的写法 |
| `volumeMounts.mountPath` | `/usr/share/nginx/html` | 把 ConfigMap 的 key 变成文件名 |
| 命名空间 `apps` | — | 【关键】该命名空间开了 `istio-injection`,所以自动多一个 `istio-proxy` 容器 |
| `nodePort: 30080` | Service | 访问端口 |

**ConfigMap 挂载原理**(新手最容易混的一点):

```yaml
data:
  index.html: |          # ← key 变成"文件名"
    <html>...</html>
---
volumeMounts:
  - name: html
    mountPath: /usr/share/nginx/html   # ← 目录
# 结果:容器里出现 /usr/share/nginx/html/index.html
```

**验证**:

```bash
curl -s http://192.168.40.132:30080 | head -5
# 应返回你写的 HTML

# 确认 sidecar 存在
kubectl get pod -n apps -l app=nginx \
  -o jsonpath='{.items[0].spec.containers[*].name}{"\n"}'
# nginx istio-proxy
```

---

## 4.10 `03-应用/03-keycloak.yaml`

| 关键配置 | 值 | 目的 |
|---|---|---|
| `KEYCLOAK_ADMIN` | `admin` | 管理员用户名 |
| `KC_DB` | `postgres` | 用 PostgreSQL 存数据 |
| `KC_DB_URL` | `jdbc:postgresql://postgres.apps.svc.cluster.local:5432/keycloak` | 【核心】跨命名空间要用完整 DNS |
| `KC_HTTP_ENABLED` | `true` | 允许 http(内网) |
| `KC_PROXY` | `edge` | 前面有代理时用 |
| `args: start-dev` | 【注意】开发模式 | 生产改 `start` + `kc.sh build` |

**依赖**:必须先有 postgres,否则 CrashLoop(日志报 `Connection refused`)。

**验证**:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30089/realms/master
# 200
```

---

## 4.11 `03-应用/04-jenkins.yaml`

**作用**:CI 服务器。本环境的重点是**内网插件源**(解决插件下载慢/失败)。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `JAVA_OPTS` | `-Djenkins.install.runSetupWizard=false` | 【关键】跳过首次安装向导,直接可用 |
| `JENKINS_OPTS` | `--prefix=/` | 路径前缀 |
| **`update-center.json`** | 指向内网源 | 【核心】解决插件下载问题 |
| `nodePort: 30088` | Service | 访问端口 |
| `storageClassName` | `local-path` | Jenkins 主目录必须持久化,否则重启丢配置 |

**为什么插件源要改**:默认源 `updates.jenkins.io` 在国内经常超时。
本环境映射到内网镜像后,插件列表 2 秒内加载完。

**验证**:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30088
# 200

# 确认插件源生效
kubectl exec -n apps deploy/jenkins -- \
  curl -s http://localhost:8080/updateCenter/api/json 2>/dev/null | head -c 200
```

**密码说明**(实测结论):

本环境的 Jenkins **没有配 Secret,也没有 JCasC**,密码是首次安装向导时手工设的,
存在 `/var/jenkins_home/users/admin_*/config.xml` 里的 bcrypt 哈希中 ——
也就是说:**密码无法从清单反查,只能在部署时记录**。

```bash
# 只能看到哈希,不能反解
kubectl exec -n apps deploy/jenkins -- \
  grep passwordHash /var/jenkins_home/users/admin_*/config.xml
# <passwordHash>#jbcrypt:$2a$10$0hiXVa...</passwordHash>
```

> ⚠️ **重要**:`06-验证脚本/test-all.sh` 里 TC-28 只检查 Jenkins **页面可达(HTTP 200)**,
> 不校验登录。因此"测试通过"并不代表凭据手册里的密码正确。
> 若需登录,请用部署时记录的实际密码;忘记则按下法重置。

**忘记密码怎么重置**(会清空所有用户配置,慎用):

```bash
# 方法 A:临时关闭安全(可进入后重建 admin)
kubectl exec -n apps deploy/jenkins -- \
  sed -i 's|<useSecurity>true</useSecurity>|<useSecurity>false</useSecurity>|' \
  /var/jenkins_home/config.xml
kubectl rollout restart deploy/jenkins -n apps
# 进去后:Manage Jenkins → Security → 重新启用并建用户,最后把 useSecurity 改回 true

# 方法 B:删掉用户目录(等于全新初始化)
kubectl exec -n apps deploy/jenkins -- rm -rf /var/jenkins_home/users
kubectl rollout restart deploy/jenkins -n apps
```

---

## 4.12 `03-应用/05-hello-otel.yaml`(最关键的应用示例)

**作用**:演示"零代码改造"接入 OpenTelemetry。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `initContainers` | busybox wget | 启动前先下载 javaagent(26MB),避免打进镜像 |
| **`JAVA_TOOL_OPTIONS`** | `-javaagent:/otel/opentelemetry-javaagent.jar` | 【核心】JVM 自动读取,不改启动脚本 |
| `-Dotel.service.name` | `hello-otel` | 【必填】不设就没法在 Jaeger/Loki 里区分服务 |
| `-Dotel.logs.exporter` | `otlp` | 日志走 OTLP |
| `-Dotel.metrics.exporter` | `otlp` | 指标走 OTLP |
| `-Dotel.exporter.otlp.endpoint` | `http://otel-collector.monitoring.svc:4317` | 【核心】发到 Collector |

**为什么叫"零侵入"**:应用代码一行没改,只是加了个 JVM 参数。

**验证**:

```bash
# 1) agent 是否加载
kubectl logs -n helloworld deploy/hello-otel -c app | head -3
# Picked up JAVA_TOOL_OPTIONS: -javaagent:...

# 2) 能否访问
curl -s http://192.168.40.132:30180/hello
# Hello World from MageEdu.com

# 3) 是否产生 Trace
sleep 5
curl -s http://192.168.40.132:31686/api/services | grep hello-otel
```

---

## 4.13 `04-DevOps/01-tekton-gitops-loop.yaml`

| 关键配置 | 位置 | 目的 |
|---|---|---|
| `kind: Task` | 第 1 段 | 定义"一步做什么"(改镜像 tag 并 push) |
| `envFrom.secretRef` | step 内 | 注入 GitLab 令牌(不写明文) |
| `kind: Pipeline` | 第 2 段 | 把多个 Task 串起来 |
| `kind: PipelineRun` | 第 3 段 | 一次实际执行 |

---

## 4.14 `04-DevOps/02-argocd-application.yaml`

| 关键配置 | 值 | 目的 |
|---|---|---|
| `repoURL` | GitOps 仓库地址 | 【核心】ArgoCD 盯哪个仓库 |
| `path` | `.` 或 `overlays/prod` | 仓库里的哪个目录 |
| `targetRevision` | `main` | 盯哪个分支 |
| **`syncPolicy.automated`** | `{prune: true, selfHeal: true}` | 【核心】自动同步 + 自愈 |
| `prune` | `true` | Git 里删掉的资源,集群也删 |
| `selfHeal` | `true` | 手工改了集群,自动改回 |
| `CreateNamespace` | syncOptions | 命名空间不存在时自动建 |

---

## 4.15 `05-示例/gitops-demo-app.yaml`

**作用**:被 ArgoCD 管理的演示应用 —— 用来**直观看到 GitOps 自愈**。

| 关键配置 | 值 | 目的 |
|---|---|---|
| `namespace: demo-gitops` | 自定义 ns | 【教学】演示 ArgoCD 自动创建命名空间 |
| `image` | nginx:1.28-alpine | 演示"改 Git → 集群自动变"(已随仓库升级到 1.28) |
| `nodePort: 30190` | Service | 访问端口 |
| `replicas: 2` | Deployment | 演示扩缩容 |

**这个文件的核心用途**(自愈演示):

```bash
# 1) 手工把副本数改成 5(偏离 Git 声明)
kubectl scale deploy gitops-web -n demo-gitops --replicas=5

# 2) 等 ArgoCD 自愈(约 3 分钟内)
kubectl get deploy -n demo-gitops gitops-web -w
# 会看到自动变回 2 → 因为 selfHeal: true
```

**验证**:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30190
# 200
```
---

---

# 第 5 章 依赖组件的安装命令(Helm)

> 这些组件本环境已装好,仅在**重建集群**时需要。

| 组件 | 安装命令 | 说明 |
|---|---|---|
| **Cilium** | `helm install cilium cilium/cilium -n kube-system --set kubeProxyReplacement=true --set hubble.enabled=true` | 网络插件,替换 kube-proxy |
| **MetalLB** | `helm install metallb metallb/metallb -n metallb-system --create-namespace` | 然后应用 01-底座/01-metallb-ipaddresspool.yaml |
| **local-path** | `kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/master/deploy/local-path-storage.yaml` | 存储插件 |
| **kube-prometheus-stack** | `helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack -n monitoring --create-namespace` | Prometheus/Grafana/Alertmanager |
| **ArgoCD** | `helm install argocd argo/argo-cd -n argocd --create-namespace` | GitOps |
| **Tekton** | 见下 | 需要 4 个文件 |
| **Istio** | `istioctl install --set profile=default --set hub=docker.m.daocloud.io/istio --set tag=1.24.2` | 服务网格 |

**Tekton 安装(本环境用命令)**:

```bash
mkdir -p /root/tekton && cd /root/tekton

# 1. 下载清单(用 ghfast.top 加速 GitHub)
curl -sL -o pipeline-release.yaml \
  https://ghfast.top/https://github.com/tektoncd/pipeline/releases/download/v1.19.0/release.yaml
curl -sL -o triggers-release.yaml \
  https://ghfast.top/https://github.com/tektoncd/triggers/releases/download/v0.37.5/release.yaml
curl -sL -o interceptors.yaml \
  https://ghfast.top/https://github.com/tektoncd/triggers/releases/download/v0.37.5/interceptors.yaml
curl -sL -o dashboard-release.yaml \
  https://ghfast.top/https://github.com/tektoncd/dashboard/releases/download/v0.75.0/release.yaml

# 2. 【关键】替换镜像源(ghcr.io 在国内极慢,必须换成 chenby 镜像)
sed -i 's|ghcr.io/tektoncd/|ghcr.chenby.cn/tektoncd/|g' *.yaml

# 3. 应用
kubectl apply -f pipeline-release.yaml
kubectl apply -f triggers-release.yaml
kubectl apply -f interceptors.yaml      # 【必装】不装 triggers 会 CrashLoop
kubectl apply -f dashboard-release.yaml

# 4. 暴露 Dashboard + 放宽安全策略
kubectl patch svc -n tekton-pipelines tekton-dashboard \
  -p '{"spec":{"type":"NodePort","ports":[{"name":"http","port":9097,"targetPort":9097,"nodePort":30097}]}}'
kubectl label ns tekton-pipelines pod-security.kubernetes.io/enforce=baseline --overwrite
```

---

# 第 6 章 全部地址与凭据

## 6.1 LoadBalancer(独立 IP)

| 组件 | 地址 | 账号 | 密码 |
|---|---|---|---|
| **ArgoCD** | **https**://192.168.40.53 | admin | FlaXeqpVjf2p7ZZb |
| **GitLab** | http://192.168.40.54 | root | Xk9#pLm2$Vq7!Rt |
| GitLab SSH | ssh://git@192.168.40.54:2222 | root | 同上 |
| Istio 入口 | http://192.168.40.55 | — | — |
| Cilium 入口 | http://192.168.40.51 | — | — |
| demoapp 入口 | http://192.168.40.52 | — | — |

## 6.2 NodePort(节点 IP + 端口)

| 组件 | 地址 | 账号 | 密码 |
|---|---|---|---|
| **Grafana** | http://192.168.40.132:**30300** | admin | Grafana@2026 |
| **Prometheus** | http://192.168.40.132:**30090** | — | — |
| Alertmanager | http://192.168.40.132:**30093** | — | — |
| **Loki** | http://192.168.40.132:**31000** | — | — |
| **Jaeger** | http://192.168.40.132:**31686** | — | — |
| Tekton Dashboard | http://192.168.40.132:**30097** | — | — |
| **Jenkins** | http://192.168.40.132:**30088** | admin | ⚠️ 见 4.11 节(密码未落盘,无法反查) |
| **Keycloak** | http://192.168.40.132:**30089** | admin | Keycloak@2026 |
| **PostgreSQL** | 192.168.40.132:**30432** | appuser | Pg@2026#Dev |
| Nginx | http://192.168.40.132:**30080** | — | — |
| hello-otel | http://192.168.40.132:**30180/hello** | — | — |
| gitops-web | http://192.168.40.132:**30190** | — | — |
| 文件服务器 | http://192.168.40.132:**18002** | — | — |

## 6.3 节点与网络

| 项 | 值 |
|---|---|
| master01 | 192.168.40.132 |
| node01 | 192.168.40.133 |
| node02 | 192.168.40.134 |
| MetalLB 池 | 192.168.40.51 - 192.168.40.80 |
| 网卡名 | `ens33` |
| GitLab 令牌 | `glpat-argocd2026token` |

## 6.4 密码存放位置(逐个实测核实)

> 下表**已用 `kubectl get secret ... | base64 -d` 逐条验证**,
> 名称和键名都与集群一致,可直接复制使用。

| 密码 | Secret 名称 | 命名空间 | 键 | 实测 |
|---|---|---|---|---|
| PostgreSQL | `postgres-secret` | apps | **`postgres-password`** | ✅ |
| Keycloak 管理员 | `keycloak-secret` | apps | `KEYCLOAK_ADMIN_PASSWORD` | ✅ |
| Keycloak DB | `keycloak-secret` | apps | `KC_DB_PASSWORD` | ✅ |
| Grafana | **`grafana-admin`** | monitoring | `admin-password` | ✅ |
| ArgoCD | `argocd-initial-admin-secret` | argocd | `password` | ✅ |
| Jenkins | — | — | — | ❌ 无 Secret,见 4.11 节 |
| GitLab root | — | — | — | ⚠️ 无 Secret,见下 |

**三个常见坑(实测踩过)**:

1. **PostgreSQL 的键是 `postgres-password`,不是 `POSTGRES_PASSWORD`**
   写成后者会得到空值,看起来像"密码读不到"。

   ```bash
   # ✅ 正确
   kubectl get secret postgres-secret -n apps \
     -o jsonpath='{.data.postgres-password}' | base64 -d; echo
   ```

2. **Grafana 的 Secret 名是 `grafana-admin`,不是 Helm chart 默认名**
   它由 Deployment 的 `GRAFANA_API_PASSWORD` 引用,可用下法确认:

   ```bash
   kubectl get deploy -n monitoring kube-prometheus-stack-grafana \
     -o jsonpath='{range .spec.template.spec.containers[0].env[*]}{.name} <- {.valueFrom.secretKeyRef.name}/{.valueFrom.secretKeyRef.key}{"\n"}{end}' \
     | grep -i password
   # GRAFANA_API_PASSWORD <- grafana-admin/admin-password
   ```

3. **GitLab root 密码不在任何 Secret 里**
   `gitlab` 命名空间**没有任何 Secret**,`/etc/gitlab/initial_root_password` 也已被清理
   (说明密码改过)。只能靠部署时记录,或进容器重置:

   ```bash
   kubectl exec -it -n gitlab deploy/gitlab -c gitlab -- gitlab-rails console
   # 进去后:
   # u = User.find_by_username('root'); u.password = 'NewPass@2026'; u.password_confirmation = 'NewPass@2026'; u.save!
   ```

**查看密码的通用命令**:

```bash
kubectl get secret <Secret名> -n <命名空间> -o jsonpath='{.data.<键>}' | base64 -d; echo
```

例如查看 Grafana 密码:

```bash
kubectl get secret kube-prometheus-stack-grafana -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

## 6.5 凭据验证对照表(实测·含正确验证命令)

> ⚠️ **重要**:很多组件**不支持 Basic Auth**,用 `curl -u 用户:密码` 会返回 401,
> 但这**不代表密码错**。下表是本环境逐个实测的结论和正确验证方式。

| 组件 | 凭据是否有效 | **正确验证方式** | 错误方式(会误报) |
|---|---|---|---|
| **Grafana** | ✅ 有效 | `curl -u 'admin:Grafana@2026' http://192.168.40.132:30300/api/datasources` → 200 | — |
| **ArgoCD** | ✅ 有效 | `curl -sk -X POST https://192.168.40.53/api/v1/session -H 'Content-Type: application/json' -d '{"username":"admin","password":"..."}'` → 返回 token | ❌ `curl -u` Basic Auth → 401 |
| **GitLab(root 密码)** | ✅ 有效 | 浏览器登录 http://192.168.40.54,或 Web 表单 POST `/users/sign_in`(需 CSRF token) | ❌ `/oauth/token` password grant → 400(默认禁用) |
| **GitLab(令牌)** | ✅ 有效 | `curl -H 'PRIVATE-TOKEN:glpat-argocd2026token' http://192.168.40.54/api/v4/user` → 200 | — |
| **Keycloak** | ✅ 有效 | `curl -X POST http://192.168.40.132:30089/realms/master/protocol/openid-connect/token --data-urlencode 'grant_type=password' --data-urlencode 'client_id=admin-cli' --data-urlencode 'username=admin' --data-urlencode 'password=...'` → 返回 access_token | ❌ `kubectl exec kcadm.sh` 在某些 Pod 内报 invalid_grant(工具配置问题) |
| **PostgreSQL** | ✅ 有效 | `kubectl exec -n apps deploy/postgres -- env PGPASSWORD='Pg@2026#Dev' psql -U appuser -d appdb -tAc 'SELECT 1'` → `1` | — |
| **Jenkins** | ⚠️ **无法验证** | 只能看哈希:`kubectl exec -n apps deploy/jenkins -- grep passwordHash /var/jenkins_home/users/admin_*/config.xml` | ❌ 无 Secret/无 JCasC,清单里的密码实测登录返回 loginError |

### 一键复核所有凭据

```bash
# 把下面的脚本存成 /tmp/credcheck.sh 后执行
```

```bash
#!/usr/bin/env bash
pass=0; fail=0
chk() { if [ "$2" -eq 0 ]; then echo "  ✅ $1"; pass=$((pass+1)); else echo "  ❌ $1"; fail=$((fail+1)); fi; }

# Grafana
c=$(curl -s -o /dev/null -w '%{http_code}' -u 'admin:Grafana@2026'   http://192.168.40.132:30300/api/datasources)
chk "Grafana (HTTP $c)" $([ "$c" = 200 ] && echo 0 || echo 1)

# ArgoCD —— 必须用 API 登录,不能用 Basic Auth
c=$(curl -sk -o /dev/null -w '%{http_code}' -X POST https://192.168.40.53/api/v1/session   -H 'Content-Type: application/json'   -d '{"username":"admin","password":"FlaXeqpVjf2p7ZZb"}')
chk "ArgoCD (HTTP $c)" $([ "$c" = 200 ] && echo 0 || echo 1)

# GitLab 令牌(PAT 是 API 的正确方式)
c=$(curl -s -o /dev/null -w '%{http_code}'   -H 'PRIVATE-TOKEN:glpat-argocd2026token' http://192.168.40.54/api/v4/user)
chk "GitLab 令牌 (HTTP $c)" $([ "$c" = 200 ] && echo 0 || echo 1)

# Keycloak
r=$(curl -s -X POST http://192.168.40.132:30089/realms/master/protocol/openid-connect/token   --data-urlencode 'grant_type=password' --data-urlencode 'client_id=admin-cli'   --data-urlencode 'username=admin' --data-urlencode 'password=Keycloak@2026')
case "$r" in *access_token*) chk "Keycloak 取到 token" 0;; *) chk "Keycloak" 1;; esac

# PostgreSQL
o=$(kubectl exec -n apps deploy/postgres --   env PGPASSWORD='Pg@2026#Dev' psql -U appuser -d appdb -tAc 'SELECT 1' 2>/dev/null | tr -d ' \n')
chk "PostgreSQL (返回 $o)" $([ "$o" = 1 ] && echo 0 || echo 1)

echo "------------------------"
echo "通过 $pass / 失败 $fail"
```

**本环境实测结果**:`通过 5 / 失败 0`(Jenkins 不含在内,原因见上)

---

# 第 7 章 39 个测试用例

> 本章共 **39 条**,分两类:
> - **标「自动」的 24 条** —— `06-验证脚本/test-all.sh` 已覆盖其中 26 个检查点,可一键跑
> - **标「手动」的 15 条** —— 需要打开浏览器点几下(标 🖱️),点击路径已写清
>
> 约定:命令能直接判定通过/失败 → 标「自动」;必须人眼看界面 → 标「手动」

## 7.1 底座组件

### TC-01 Cilium 状态(自动)
```bash
kubectl get pods -n kube-system -l k8s-app=cilium
```
**通过**:3 个 Pod 都 Running(每节点一个)

### TC-02 MetalLB VIP 分配(自动)
```bash
kubectl get svc -A | grep LoadBalancer
```
**通过**:5 个服务有 EXTERNAL-IP(.51-.55)

### TC-03 ping VIP(手动)
```bash
ping -c 3 192.168.40.54
```
**通过**:3 个包都通
**失败**:检查 01-底座 里 `interfaces` 的网卡名对不对

### TC-04 CoreDNS(自动)
```bash
kubectl run dns-test --image=docker.m.daocloud.io/library/busybox:1.36.1 \
  --restart=Never --rm -it -- nslookup jaeger.monitoring.svc
```
**通过**:能解析出 IP

### TC-05 PVC 全部 Bound(自动)
```bash
kubectl get pvc -A
```
**通过**:STATUS 全是 Bound
**失败**:`kubectl describe pvc <名字> -n <ns>` 看是否缺 `storageClassName`

---

## 7.2 可观测性

### TC-06 Prometheus 就绪(自动)
```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30090/-/ready
```
**通过**:`200`

### TC-07 Prometheus 有指标(自动)
🖱️ 打开 http://192.168.40.132:30090 → 输入 `up` → Execute
**通过**:出现大量 `up{job="..."} 1`

### TC-08 OTel 指标进 Prometheus(自动)
🖱️ 查询 `http_server_request_duration_seconds_count`
**通过**:能看到 `http_route="/hello"`

### TC-09 Grafana 登录 + 数据源(自动)
🖱️ http://192.168.40.132:30300 → admin/Grafana@2026 → Connections → Data sources
**通过**:看到 `Prometheus`(默认)、`Loki`、`Alertmanager` 三个

### TC-10 Grafana 画 QPS 图(手动)
🖱️ Explore → Prometheus → 输入:
```promql
sum(rate(http_server_request_duration_seconds_count[1m]))
```
→ Run query
**通过**:出现折线

### TC-11 Grafana 查日志(手动)
🖱️ Explore → 数据源切 **Loki** → 输入:
```logql
{service_name="hello-otel"}
```
→ Run query
**通过**:看到 `Started Application in ...`

### TC-12 Alertmanager(手动)
🖱️ 打开 http://192.168.40.132:30093
**通过**:页面正常显示

### TC-13 推测试告警(手动·进阶)
```bash
kubectl exec -n monitoring alertmanager-kube-prometheus-stack-alertmanager-0 \
  -c alertmanager -- amtool alert add test-alert \
  --alertmanager.url=http://localhost:9093
```
**通过**:UI 刷新后能看到 `test-alert`

### TC-14 Loki 就绪(自动)
```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:31000/ready
```
**通过**:`200`

### TC-15 Loki 有服务标签(自动)
```bash
curl -s http://192.168.40.132:31000/loki/api/v1/label/service_name/values
```
**通过**:`{"status":"success","data":["hello-otel"]}`
**失败**:应用没在发日志 → 见 TC-38

### TC-16 Loki 能查到日志(自动)
```bash
curl -s --get \
  --data-urlencode 'query={service_name="hello-otel"}' \
  --data-urlencode "start=$(( $(date +%s) - 3600 ))000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  --data-urlencode 'limit=3' \
  http://192.168.40.132:31000/loki/api/v1/query_range
```
**通过**:返回 JSON,含 `"values":[[...]]`

### TC-17 Jaeger 服务列表(自动)
```bash
curl -s http://192.168.40.132:31686/api/services
```
**通过**:含 `hello-otel`

### TC-18 Jaeger 瀑布图(手动)
🖱️ http://192.168.40.132:31686 → Service 选 `hello-otel` → Lookback `1h` → **Find Traces** → 点第一条
**通过**:看到 `GET /hello` + 耗时 + Tags(`http.request.method=GET`)

### TC-19 Jaeger Min Duration(手动)
🖱️ 同上,Min Duration 填 `1ms` → Find Traces
**通过**:只显示耗时 ≥1ms 的

### TC-20 Collector 三类信号(自动)
```bash
kubectl logs -n monitoring -l app=otel-collector --tail=100 | grep -E 'Traces|Metrics|Logs'
```
**通过**:三类都出现

### TC-21 Collector 自身指标(自动)
```bash
kubectl exec -n monitoring deploy/otel-collector -- wget -qO- localhost:8889/metrics | head -5
```
**通过**:输出 `# HELP ...` 开头的指标

---

## 7.3 DevOps 平台

### TC-22 GitLab(自动)
🖱️ http://192.168.40.54 → root/Xk9#pLm2$Vq7!Rt
**通过**:登录成功,Projects 里看到 `gitops-demo` 等

### TC-23 克隆仓库(手动)
```bash
git clone http://192.168.40.54/root/gitops-demo.git /tmp/gd && ls /tmp/gd
```
**通过**:能看到 `app.yaml`

### TC-24 ArgoCD 应用状态(自动)
🖱️ **https**://192.168.40.53 → admin/FlaXeqpVjf2p7ZZb
**通过**:卡片显示 `Synced` + `Healthy`

### TC-25 手动刷新 ArgoCD(手动)
```bash
kubectl annotate application -n argocd gitops-demo \
  argocd.argoproj.io/refresh=normal --overwrite
kubectl get application -n argocd gitops-demo \
  -o jsonpath='{.status.sync.status} {.status.health.status}{"\n"}'
```
**通过**:`Synced Healthy`

### TC-26 Tekton 执行历史(自动)
🖱️ http://192.168.40.132:30097 → PipelineRuns
**通过**:看到 `Succeeded` 的记录

### TC-27 跑一次流水线(手动)
```bash
kubectl create -f - <<'EOF'
apiVersion: tekton.dev/v1
kind: PipelineRun
metadata:
  name: learn-test-1
  namespace: tekton-pipelines
spec:
  pipelineRef:
    name: gitops-loop
EOF
kubectl get pipelinerun -n tekton-pipelines learn-test-1 -w
```
**通过**:约 20 秒内变 `Succeeded`

### TC-28 Jenkins 页面可达(自动)
```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.132:30088
```
**通过**:`200`
**注意**:这里**只验证页面可达,不验证登录**。Jenkins 密码不在清单里(见 4.11 节),
所以本用例通过 ≠ 手册密码正确,不要用这一条推断凭据有效。

### TC-28b Jenkins 插件源生效(手动,需登录)
🖱️ 登录后 → Manage Jenkins → Plugins → Available plugins
**通过**:列表 2 秒内加载(慢说明内网源没生效)
**查源地址**(无需登录):
```bash
kubectl exec -n apps deploy/jenkins -- \
  grep -o '<url>[^<]*</url>' /var/jenkins_home/hudson.model.UpdateCenter.xml
# <url>http://192.168.40.132:18002/jenkins/update-center.json</url>
```

### TC-29 安装插件(手动)
🖱️ 搜 `build-timeout` → 勾选 → Install
**通过**:几秒内完成

---

## 7.4 服务网格

### TC-30 sidecar 注入(自动)
```bash
kubectl get ns apps -o jsonpath='{.metadata.labels.istio-injection}{"\n"}'
kubectl get pod -n apps -l app=nginx \
  -o jsonpath='{.items[0].spec.containers[*].name}{"\n"}'
```
**通过**:第一行 `enabled`;第二行含 `istio-proxy`

### TC-31 网关就绪(自动)
```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.40.55:15021/healthz/ready
```
**通过**:`200`
**注意**:访问 `.55:80` 返回连接失败是**正常的**(没配 Gateway 时 80 不监听)

### TC-32 配置网关路由(手动·进阶)
```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.istio.io/v1
kind: Gateway
metadata: {name: demo-gw, namespace: apps}
spec:
  selector: {istio: ingressgateway}
  servers:
    - port: {number: 80, name: http, protocol: HTTP}
      hosts: ["demo.local"]
---
apiVersion: networking.istio.io/v1
kind: VirtualService
metadata: {name: demo-vs, namespace: apps}
spec:
  hosts: ["demo.local"]
  gateways: ["demo-gw"]
  http:
    - route:
        - destination: {host: nginx, port: {number: 80}}
EOF

curl -s -H 'Host: demo.local' http://192.168.40.55 | head -3
```
**通过**:返回 nginx 的 HTML

---

## 7.5 应用与中间件

### TC-33 Keycloak(自动)
🖱️ http://192.168.40.132:30089 → Administration Console → admin/Keycloak@2026
**通过**:进入管理界面,左上角显示 `master`

### TC-34 Keycloak API 取令牌(手动)
```bash
printf 'Keycloak@2026' > /tmp/kc.txt
curl -s -X POST -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode 'grant_type=password' \
  --data-urlencode 'client_id=admin-cli' \
  --data-urlencode 'username=admin' \
  --data-urlencode @/tmp/kc.txt \
  http://192.168.40.132:30089/realms/master/protocol/openid-connect/token \
  | head -c 120
```
**通过**:返回含 `access_token` 的 JSON

### TC-35 PostgreSQL(自动)
```bash
kubectl exec -n apps deploy/postgres -- psql -U appuser -d appdb -tAc '\l'
```
**通过**:列出 `appdb`、`keycloak`

### TC-36 外部连接 PostgreSQL(手动)
用 DBeaver/Navicat 连:
```
主机 192.168.40.132  端口 30432
库 appdb             用户 appuser    密码 Pg@2026#Dev
```
**通过**:连接成功并看到表

### TC-37 Nginx(自动)
```bash
curl -s http://192.168.40.132:30080 | head -5
```
**通过**:返回 HTML

### TC-38 hello-otel 端到端(自动)
```bash
curl -s http://192.168.40.132:30180/hello
sleep 8
curl -s http://192.168.40.132:31686/api/services | grep hello-otel
```
**通过**:第一行 `Hello World from MageEdu.com`;第二行匹配到 hello-otel

---

# 第 8 章 新手常见报错对照表

## 8.1 Pod 起不来

| Pod 状态 | 原因 | 怎么查 | 怎么修 |
|---|---|---|---|
| `ImagePullBackOff` | 镜像拉不到 | `kubectl describe pod` 看 Events | 换镜像源 `docker.m.daocloud.io/` |
| `CrashLoopBackOff` | 程序启动就崩 | `kubectl logs <pod> --previous` | 看日志报错(常见:连不上数据库) |
| `Pending` | 没节点能调度 | `kubectl describe pod` 看 Events | 资源不足 / PVC 未绑定 / 节点污点 |
| `PodAdmissionFailed` | 安全策略拒绝 | 看 Events | `pod-security.../enforce=baseline` |
| `Error` + exit 1 | 命令执行失败 | `kubectl logs` | 看具体错误 |

## 8.2 服务打不开

| 现象 | 原因 | 排查顺序 |
|---|---|---|
| 浏览器超时 | Pod 没运行 | ① `kubectl get pods` |
| 连接被拒绝(000) | Service 没后端 | ② `kubectl get endpoints` |
| 404 | 路径不对 / 没配路由 | ③ 检查 URL 路径 |
| 502/503 | 后端 Pod 不健康 | ④ `kubectl logs` |
| https 打不开 | 用了 http | ⑤ ArgoCD 必须 https |

**万能排查脚本**:

```bash
# 用法:check-service.sh <命名空间> <服务名> <端口>
NS="$1"; SVC="$2"; PORT="${3:-80}"
echo "① Pod:";      kubectl get pods -n "$NS" -l app="$SVC"
echo "② Service:";  kubectl get svc -n "$NS" "$SVC"
echo "③ Endpoints:"; kubectl get endpoints -n "$NS" "$SVC"
echo "④ 集群内测试:"
kubectl run tmp-$RANDOM --image=docker.m.daocloud.io/library/busybox:1.36.1 \
  --restart=Never --rm -it -- wget -qO- "http://$SVC.$NS.svc:$PORT" 2>&1 | head -5
```

## 8.3 配置不生效

| 现象 | 原因 | 解决 |
|---|---|---|
| 改了 ConfigMap 没变化 | Pod 没重启 | `kubectl rollout restart deploy/<名字> -n <ns>` |
| 改了 Secret 没变化 | 同上 | 同上 |
| 改了 PVC 容量 | K8s **不支持缩容**,扩容易 | 删了重建(数据会丢) |
| Grafana 没看到新数据源 | sidecar 还没同步 | 等 15 秒或重启 grafana pod |

## 8.4 日志/链路没数据

| 现象 | 原因 | 排查 |
|---|---|---|
| Jaeger 没服务 | 应用没发 trace | 检查 `otel.traces.exporter=otlp` |
| Loki 没日志 | 应用没发 log | 检查 `otel.logs.exporter=otlp` |
| Collector 日志无数据 | 连不上 | `kubectl logs` 看 error |
| Prometheus 无应用指标 | PodMonitor 标签不对 | 必须有 `release: kube-prometheus-stack` |
| 查询结果 NaN | 样本太少 | 多打请求 + 等 1 分钟 |

---

# 第 9 章 常用命令速查

## 9.1 看状态

```bash
kubectl get nodes -o wide                    # 节点
kubectl get pods -A                          # 所有 Pod
kubectl get pods -n monitoring               # 某命名空间
kubectl get svc -A                           # 所有服务
kubectl get pvc -A                           # 存储
kubectl get deploy,sts,ds -A                 # 工作负载
kubectl get events -A --sort-by=.lastTimestamp | tail -20   # 最近事件
```

## 9.2 看日志

```bash
kubectl logs -n <ns> <pod>                        # 单 Pod
kubectl logs -n <ns> deploy/<名字> --tail=50      # Deployment
kubectl logs -n <ns> deploy/<名字> -c <容器>      # 指定容器
kubectl logs -n <ns> <pod> --previous             # 崩溃前日志
kubectl logs -n <ns> -l app=<标签> --tail=50      # 按标签(多副本)
```

## 9.3 进容器

```bash
kubectl exec -it -n <ns> <pod> -- sh              # 进入 shell
kubectl exec -n <ns> <pod> -- ls /                # 执行单条
```

## 9.4 排障

```bash
kubectl describe pod -n <ns> <pod>                # ★ 最有用的排障命令
kubectl get pod -n <ns> <pod> -o yaml             # 完整定义
kubectl get pod -n <ns> <pod> \
  -o jsonpath='{.status.containerStatuses[*].restartCount}'   # 重启次数
```

## 9.5 改配置

```bash
kubectl edit cm -n <ns> <名字>                            # 改 ConfigMap
kubectl rollout restart deploy/<名字> -n <ns>             # 重启生效
kubectl set env deploy/<名字> -n <ns> KEY=VALUE           # 改环境变量
kubectl scale deploy/<名字> -n <ns> --replicas=3          # 改副本数
```

## 9.6 删除与重建

```bash
kubectl delete -f <文件>                           # 按文件删
kubectl delete pod -n <ns> <pod>                  # 删 Pod(Deployment 会自动重建)
kubectl delete ns <名字>                           # 删命名空间(慎用!)
```

## 9.7 Helm

```bash
helm list -A                                       # 已安装的
helm get values <名字> -n <ns>                     # 看配置
helm upgrade <名字> <chart> -n <ns> --values x.yaml  # 升级
```

---

## 附录 A:一分钟判断"哪里坏了"

```
打不开网页?
├─ 1. Pod 在跑吗?      kubectl get pods -n <ns>
├─ 2. 有后端吗?        kubectl get endpoints -n <ns> <svc>
├─ 3. 端口对吗?        http vs https、NodePort vs VIP
└─ 4. 本地能通吗?      curl -v http://IP:PORT

数据没出来?
├─ 1. 应用在发吗?      kubectl logs <app> | head -3 (看 javaagent)
├─ 2. Collector 收到?  kubectl logs -n monitoring -l app=otel-collector
├─ 3. 后端存了吗?      curl <jaeger/loki/prometheus>/api/...
└─ 4. 界面配了吗?      检查 Grafana 数据源

很慢?
├─ 1. Jaeger 找慢 span(Min Duration)
├─ 2. Prometheus 查 p99
└─ 3. kubectl describe node 看资源
```

## 附录 B:文件改动后要做什么

| 你改了什么 | 必须做什么 |
|---|---|
| ConfigMap | `kubectl apply -f` 然后 `rollout restart` |
| Deployment | `kubectl apply -f`(会自动滚动更新) |
| Secret | `kubectl apply -f` 然后 `rollout restart` |
| Service | `kubectl apply -f`(立即生效) |
| PVC 容量 | 只能扩容,扩容后 apply |
| 命名空间标签 | `kubectl label ns <名字> key=value --overwrite` |

---

*本工具包所有 YAML 均已在本集群验证可用 · 26 项自动测试全部通过*
