# Qinglan L3 Guard｜青嵐 LuCI 主題與 L3 裝置分流

[下載 v1.0.0 安裝包](https://github.com/liuyongchao/qinglan-l3-guard/releases/download/v1.0.0/qinglan-l3-guard-1.0.0.tar.gz) · [SHA256SUMS](https://github.com/liuyongchao/qinglan-l3-guard/releases/download/v1.0.0/SHA256SUMS) · [發行說明](https://github.com/liuyongchao/qinglan-l3-guard/releases/latest)

一個倉庫包含青嵐 2.1 主題、LuCI 選單與權限、RPC 後端、WireGuard 與 sing-box 啟動腳本、直連 DNS、裝置綁定、防護和健康檢查。安裝包為通用 shell 安裝檔與資源的壓縮包，無需另行下載青嵐或上游 L3 後端。

**適用範圍**為 OpenWrt 25.12、LuCI、fw4、br-lan、私有 IPv4 /24、閘道尾碼 1。請先備份設備，使用本地管理連線，在維護時段驗證。本版已通過離線打包、解壓重建和模擬安裝，尚未在全新路由器驗證完整啟用流程。

## 直接使用發行包

### 1. 準備路由器

路由器需要可用的 WireGuard 對端、允許轉送上網的伺服器設定及相容的系統套件。安裝包不含任何私鑰、訂閱、伺服器或特定韌體的核心模組。OpenClash 為可選整合，使用其分流時才需自行安裝及設定。

請先確認軟體源對應目前核心版本，再補齊缺少的套件。以下為使用 apk 的參考命令。

```sh
apk update
apk add luci ip-full flock wireguard-tools kmod-wireguard nftables sing-box kmod-ipt-core xtables-legacy
```

直連 DNS 使用 dnsmasq。需要 nftset 時請確認 dnsmasq-full 可用，勿直接移除正在服務的 DNS 套件。獨立防護使用 xtables-legacy-multi，須保留 fw4。請確認 wg_us0、路由表 199、優先序 90、95、100、109、110、標記 0x199 和 0x40000000 及埠 10553、5354 沒有與其他服務衝突。

### 2. 解壓、檢查並安裝

將發行包和 SHA256SUMS 傳到路由器 /tmp。在執行前將下方三個範例值改為實際值。WG_CIDR 是對端分配的本機隧道 IP 及前綴。WAN_DEVICES 使用實際網卡名稱，以空格分隔，包含有線、撥號和無線備援。可用 `ip -4 route show default` 查當前出口。

```sh
cd /tmp
sha256sum -c SHA256SUMS && tar -xzf qinglan-l3-guard-1.0.0.tar.gz
cd qinglan-l3-guard-1.0.0
export LAN_PREFIX=10.8.9
export WG_CIDR=192.0.2.6/30
export WAN_DEVICES="wan0 wwan0"
sh install.sh --check && sh install.sh --install
```

安裝會備份被覆蓋的程式檔，在終端顯示備份目錄，保留現有 /etc/l3-tunnel 檔案並註冊主題。若已安裝發行版的青嵐套件，部分檔案會重疊，後續升級可能覆蓋修改。初次安裝後先完成下列設定再啟動。

### 3. 設定自己的節點

預設範例使用直接連線的 WireGuard 對端，sing-box 透過隧道查詢 DNS。使用中轉者可自行提供相容設定。既有配置請勿用範例覆蓋。

```sh
cd /etc/l3-tunnel
umask 077
test -e wg_us0.conf || cp wg_us0.conf.example wg_us0.conf
test -e sing-box.json || cp sing-box.json.example sing-box.json
vi wg_us0.conf
vi sing-box.json
```

- `wg_us0.conf` 使用 wg setconf 格式，填入私鑰、對端公鑰和真實 Endpoint。勿在此填入 wg-quick 的 Address 欄位。伺服器需允許此隧道 IP 並提供轉送。
- `sing-box.json` 範例採用新版 DNS 格式，請使用支援該格式的 sing-box，例如 1.13。啟動時會先執行設定檢查。
- `chnroute.txt` 預設空白。需要依地區直連時，請自行填入可信且定期維護的 IPv4 CIDR 清單，每行一條。未提供時，沒有額外的地區直連例外。
- `bypass-ips.txt` 是額外直連清單。可選的 `force-l3-cidrs.txt` 指定優先進隧道的網段。`endpoints.conf` 僅供介面顯示。

### 4. 啟用與驗證

以下命令會重啟相關服務和 rpcd，管理頁可能需要重新登入。省略 ENABLE_THEME=1 即保留原本的顯示主題。

```sh
cd /tmp/qinglan-l3-guard-1.0.0
ENABLE_THEME=1 sh activate.sh
wg show wg_us0
/usr/local/sbin/l3-health test
```

進入 **LuCI → 應用與服務 → L3 透明隧道**。先用一台測試設備切換，確認握手、出口、DNS 和區網服務。無 L3 設備時健康檢查顯示 inactive。切換後已有的長連線可能需要重建。

| 選項 | 行為 |
| --- | --- |
| L3 隧道 | 自動固定目前 IP 與 MAC，加入隧道分流及斷流保護。租約衝突時停止切換 |
| OpenClash | 解除該設備的 L3 保護，交回現有分流服務。未安裝時使用原網路路由 |
| 純直連 | 解除 L3 保護，使用直連 DNS。在 OpenClash 環境須確認其存取控制支援 MAC 排除 |

固定租約會保留。手機請使用固定的 Wi-Fi 位址。改用未知網卡或更換 MAC 後，路由器可能將其識別為新設備。

## 從這個倉庫離線打包

下載原始碼並解壓後，在倉庫根目錄執行以下命令。只使用 Python 3.9+ 標準庫和常見 POSIX 工具，不必連網、安裝 SDK 或拉取子模組。

```sh
python3 tests/check.py
python3 tests/package.py
python3 build.py
```

也可使用 `make package`。產物在 `dist/`。MANIFEST 僅列出發行所需的檔案。測試會從發行包本身再次打包、比對內容並在空目錄展開。設定好上述三個環境變數後，可使用 `sh install.sh --stage 新目錄` 檢視實際部署檔案。

## 防護邊界與回復

防護包含獨立 nftables 表、IPv4 策略路由與黑洞路由、legacy IPv4 過濾、開機保護、規則刪除事件監聽及週期健康檢查。一般 DNS、部分加密 DNS 與 UDP STUN 特徵有額外分流。無法涵蓋所有自訂 DoH。IPv6 保護依賴 nftables 及正確的 MAC。所有防護同時失效時仍可能回退普通 WAN，監聽程式無法保證零空窗。

需還原時，先確保有本地管理通道，將設備切回原模式，使用維護時段停止並停用新增服務。從安裝時顯示的備份目錄還原程式檔和原有主題設定，逐項核對 added-files，僅移除本次新增檔案。還原原本的開機服務狀態，再重新開機清除暫存規則。安裝備份不涵蓋後續 DHCP、OpenClash 和節點配置變動，請保留完整系統備份。

本專案衍生自 [ywachao/openwrt_luci_ui](https://github.com/ywachao/openwrt_luci_ui/tree/391d123a0f757494d0862fff36334e19a67df2d7)。授權、字型、圖示及上游修改範圍見 [LICENSE.md](LICENSE.md) 和 [NOTICE](NOTICE)。
