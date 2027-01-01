# Qinglan L3 Guard

適用於已安裝 [青嵐 LuCI 和 L3 後端](https://github.com/ywachao/openwrt_luci_ui/tree/391d123a0f757494d0862fff36334e19a67df2d7/extras/l3-tunnel) 的 OpenWrt 路由器。這是獨立維護的增強套件，沿用上游的三種設備模式及既有節點設定。

在青嵐選擇「L3 隧道」時，後端會嘗試固定目前 IP 和 MAC、更新 OpenClash 排除名單、套用防護並檢查結果。遇到綁定衝突會中止。切回 OpenClash 或純直連時，解除該設備的 L3 防護並保留固定租約。手機應對此 Wi-Fi 使用固定的私人位址。

## 運作方式與限制

- 依 UCI 固定租約和 L3 名單產生規則。支援具名和匿名租約，每個受保護 IP 必須對應一個唯一 MAC。
- 使用 WireGuard、策略路由表 199、黑洞路由、獨立 nftables 表及 legacy IPv4 過濾規則。保留設定內的直連目的地。
- 接管一般 DNS，針對部分加密 DNS 位址、連接埠和 UDP STUN 特徵補強分流。無法辨識所有自訂 DoH 或未知網卡。
- 開機提前建立保護，監聽指定禁止回退規則的刪除事件，另有週期巡檢。健康狀態改變會寫入系統日誌。
- 全部保護層同時失效仍可能使流量回到 WAN。事件監聽不保證零空窗，也不會自動重建整條隧道。IPv6 依賴 nftables 及正確的 MAC。
- 原部署的設備特例、網路拓撲、租約、金鑰、訂閱及節點資料均未收錄。裝置更換 MAC 或網卡後需重新辨識。

## 環境

以 OpenWrt 25.12、fw4、br-lan、私有 IPv4 /24、尾碼 1 的閘道、wg_us0 及現有 sing-box DNS 10553 為基礎。確認策略路由優先序 90、95、100、109、110，表 199 及標記 0x199、0x40000000 沒有其他用途。

先完成上游安裝與節點設定。在相符的 OpenWrt 軟體源確認核心模組版本。若尚未安裝相關依賴，可使用以下指令。

```sh
apk add ip-full flock wireguard-tools kmod-wireguard nftables sing-box kmod-ipt-core xtables-legacy
```

保留現有 fw4 和上游要求的 dnsmasq-full。套件需要獨立的 xtables-legacy-multi。請勿用 iptables-nft 替代這道獨立防護。

## 產生與安裝

下列為虛構示例。請在路由器本機替換成實際值。WAN_DEVICES 要列出所有實際上網介面，包含備援線路。WG_CIDR 是隧道本機地址，必須與既有設定一致。

```sh
export LAN_PREFIX=10.8.9
export WG_CIDR=192.0.2.6/30
export WAN_DEVICES="wan0 wwan0"
sh install.sh --check
```

在本地管理連線和維護時段操作，先備份路由器。安裝腳本將原檔備份到路由器上的獨立目錄，列出新增檔案，然後覆蓋程式。它不會自動重啟服務。啟用步驟可能使既有 L3 連線中斷，rpcd 重啟會使管理頁需要重新登入。

```sh
sh install.sh --install
/etc/init.d/l3-guard enable
/etc/init.d/l3-events enable
/etc/init.d/l3-tunnel enable
/etc/init.d/l3-guard restart
/etc/init.d/l3-events restart
/etc/init.d/l3-tunnel restart
/etc/init.d/rpcd restart
/usr/local/sbin/l3-health test
/usr/local/sbin/l3-dual audit
```

沒有啟用 L3 的設備時，健康檢查顯示 inactive。啟用後檢查日誌、DNS、外網出口與內網服務。原有長連線可能需要重新建立。

回復時先停止並停用新增的事件與巡檢服務，保留本機管理通道。依安裝時顯示的備份目錄還原原檔，核對 added-files 後移除本次新增的檔案。還原原有開機服務狀態，於維護時段重新開機清除暫存規則。備份只涵蓋程式檔，請另外保留完整配置備份。

## 離線驗證

```sh
python3 tests/check.py
```

也可用上述環境變數執行 `sh render.sh 新目錄` 檢視產物。請勿把實際產物、備份或節點設定加入 Git。離線測試涵蓋範本展開、Shell 語法、DHCP 對應與錯誤輸入。實機環境需要另外驗證。

授權與上游修改範圍見 LICENSE、NOTICE。
