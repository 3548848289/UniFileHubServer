# UniFileHub Server 部署手册（Docker）

> 日常构建、打包、部署、排障速查。忘了哪个命令就翻这里。
> 当前推荐版本：**v2.5**（`--network host` + 服务发现按客户端自适应 + nginx 同时监听 80/8080）

---

## 0. 先分清三个概念（老忘的话先看这段）

| 对象 | 例子 | 谁创建 | 说明 |
| --- | --- | --- | --- |
| 镜像 | `unifilehubserver:v2.5` | `docker build` / `docker load` | 只读模板，tag 对应版本 |
| 容器 | `unifilehubserver-v2.5` | `docker run` | 镜像的运行实例，**容器名 ≠ 镜像名** |
| 数据卷 | `unifilehub_mysql` | `docker run` 时挂载 | 数据库数据全在这里，删容器不删卷 → 数据不丢 |

**坑**：`docker start`、`docker logs`、`docker exec`、`docker rm` 后面跟的都是**容器名**；
`docker build`、`docker save`、`docker history` 后面跟的才是**镜像名:tag**。

命名约定：镜像 `unifilehubserver:vX.Y`，容器 `unifilehubserver-vX.Y`，版本号保持一致。

---

## 1. 构建镜像（改完代码后）

```bash
cd ~/windows/UniFileHubServer        # 仓库根目录（放 Dockerfile 的那层）
git pull                             # 先拿最新代码

sudo docker build -t unifilehubserver:v2.5 .
```

可选：查看镜像构建分层（确认代码确实打进去了、改了哪层）：

```bash
sudo docker history unifilehubserver:v2.5
sudo docker images                   # 看本地所有镜像和大小
```

---

## 2. 启动容器（标准命令）

```bash
sudo docker run -d \
  --name unifilehubserver-v2.5 \
  --network host \
  -p 80:80 \
  -p 8080:8080 \
  -p 3306:3306 \
  -p 5000:5000 \
  -p 5001:5001 \
  -p 5002:5002 \
  -p 5005:5005 \
  -p 5006:5006 \
  -p 15000:15000/udp \
  -v unifilehub_mysql:/var/lib/mysql \
  unifilehubserver:v2.5
```

要点：

- **`--network host` 必须有**：客户端扫描靠 UDP 广播，bridge + `-p` 转发不了广播包，客户端会扫不到服务器。
- host 模式下 `-p` 映射被 Docker 忽略（启动时会有 WARNING，属正常），端口能否访问取决于容器内服务监听。保留 `-p` 无害。
- `UNIFILEHUB_LAN_IP` **平时不用设**：Discovery 会按来问的客户端实时反查 IP，服务器换 IP / 多网卡都自动适配。只有想强制固定应答某个 IP 时才加 `-e UNIFILEHUB_LAN_IP=x.x.x.x`。
- 数据库密码等默认值见 README「默认环境变量」一节，要改就加对应 `-e`。

---

## 3. 更新版本 / 重新部署

```bash
# 1) 停掉并删除旧容器（数据在卷里，删容器不丢数据）
sudo docker stop unifilehubserver-v2.4
sudo docker rm   unifilehubserver-v2.4

# 2) 构建新镜像（见 §1），3) 用新版本号重新 run（见 §2）
```

回滚：旧镜像还在本地的话，直接用旧 tag 重新 `docker run` 一个旧版本容器即可。

---

## 4. 离线打包与导入（部署到没网的机器）

```bash
# A 机（有网/已构建）：导出镜像包
sudo docker save unifilehubserver:v2.5 | gzip > UniFileHubServer_v2.5.tar.gz

# 传到目标机
scp UniFileHubServer_v2.5.tar.gz user@目标机IP:~/windows/

# B 机（目标机）：导入后按 §2 启动
sudo docker load -i ~/windows/UniFileHubServer_v2.5.tar.gz
sudo docker images        # 确认镜像进来了
```

`docker load` 之后镜像名和 tag 保持原样，直接 `docker run` 即可，不需要重新 build。

---

## 5. 日常运维命令

```bash
sudo docker ps                                  # 看运行中的容器
sudo docker ps -a                               # 包含已退出的
sudo docker logs -f unifilehubserver-v2.5       # 跟踪日志（Ctrl+C 退出）
sudo docker logs --tail 100 unifilehubserver-v2.5

sudo docker start  unifilehubserver-v2.5        # 启动已存在的容器（容器名！）
sudo docker stop    unifilehubserver-v2.5
sudo docker restart unifilehubserver-v2.5
sudo docker rm -f  unifilehubserver-v2.5        # 强制删容器

sudo docker exec -it unifilehubserver-v2.5 bash # 进容器排查
sudo docker stats unifilehubserver-v2.5         # CPU / 内存
sudo docker inspect unifilehubserver-v2.5       # 看挂载、环境变量等元信息

sudo ss -tlnp | grep :80                        # 查宿主机端口被谁占了

# ---- 清理 ----
sudo docker ps -a                               # 先看有哪些容器（含已退出的）
sudo docker rm -f unifilehubserver-v2.4         # 删容器（跟容器名）
sudo docker rmi unifilehubserver:v2.3           # 删指定镜像（跟镜像名:tag；被容器引用时删不掉，先删容器）
sudo docker image prune -f                      # 清悬空镜像（build 产生的无 tag 中间层）
sudo docker container prune -f                  # 清掉所有已退出的容器
sudo docker system df                           # 看 Docker 总磁盘占用
sudo docker system prune -a -f                  # 大扫除：删所有未被容器使用的镜像/网络/缓存（alpine、redis 等也会被删，慎用）
```

---

## 6. 新服务器一次性准备

```bash
# 1) 装 Docker（任选其一）
curl -fsSL https://get.docker.com | sudo sh
# 或 sudo apt install docker.io

# 2) 配置国内镜像加速（可选，仅影响拉取 ubuntu:22.04 等基础镜像；失效了就换源）
sudo tee /etc/docker/daemon.json <<'EOF'
{
    "registry-mirrors": [
        "https://do.nark.eu.org",
        "https://dc.j8.work",
        "https://docker.m.daocloud.io",
        "https://dockerproxy.com",
        "https://docker.mirrors.ustc.edu.cn",
        "https://docker.nju.edu.cn"
    ]
}
EOF
sudo systemctl restart docker

# 3) 停掉宿主机自带的 MySQL，腾出 3306 端口，并禁止开机自启
sudo systemctl stop mysql
sudo systemctl disable mysql

# 4) 防火墙（若启用了 ufw）
sudo ufw allow 80,8080/tcp
sudo ufw allow 3306/tcp
sudo ufw allow 5000:5006/tcp
sudo ufw allow 15000/udp

# 5) 导入镜像（§4）→ 启动容器（§2）
```

---

## 7. 数据备份与恢复

```bash
# 备份数据库（在宿主机执行，导出 SQL）
sudo docker exec unifilehubserver-v2.5 sh -c \
  'mariadb-dump -uroot -p"$MYSQL_ROOT_PASSWORD" SmartDesk' \
  > SmartDesk_$(date +%F).sql

# 恢复
sudo docker exec -i unifilehubserver-v2.5 sh -c \
  'mariadb -uroot -p"$MYSQL_ROOT_PASSWORD" SmartDesk' \
  < SmartDesk_2026-11-08.sql

# 备份整个数据卷（文件级，含所有库）
sudo docker run --rm \
  -v unifilehub_mysql:/data \
  -v $(pwd):/backup \
  alpine tar czf /backup/unifilehub_mysql_$(date +%F).tar.gz -C /data .
```

---

## 8. 常见问题排查

**`nginx: [emerg] still could not bind()`**
容器里的 nginx 绑不上端口 → 宿主机对应端口被占。查 `sudo ss -tlnp | grep :80`：
多半是旧容器还在跑（`docker ps` 看到就 stop + rm），或宿主机自己装了 nginx / mysql，`systemctl stop nginx`（或 mysql）后 `disable`。

**客户端扫描不到服务器**
1. 容器是不是 `--network host` 起的？bridge 模式广播进不来，必现此问题。
2. `docker logs` 里 Discovery 那行是否显示 `listening on UDP 15000, detected ip: ...`；客户端扫描时应有 `replied to ... announced ip: ...`。
3. 客户端和服务端是否网络互通（同网段 / 路由可达；虚拟机注意桥接模式）。

**`Conflict. The container name "/xxx" is already in use`**
同名旧容器还在（可能已退出）→ `sudo docker rm -f 容器名` 再 run。

**`docker start unifilehubserver:v2.5` 报 No such container**
写的是镜像 tag，`start` 要容器名：`docker start unifilehubserver-v2.5`。

**git pull 报"本地修改将被合并操作覆盖"**
本地手改过仓库文件。确认改动已在远程提交里后：`git restore 文件名 && git pull`；
不确定就 `git stash && git pull && git stash pop`（pop 冲突就 restore 后 `git stash drop`）。

---

## 9. 部署成功验证清单

```bash
sudo docker ps                                        # ① 容器 Up
sudo docker logs unifilehubserver-v2.5                # ② 各服务 Starting... + [discovery] listening
curl -I http://localhost:8080/                        # ③ Web 8080 通（80 同理）
```

④ 拿另一台机器的客户端扫一遍，能自动配出各服务地址 → 全部收工。

---

© 2026 UniFileHub Team
