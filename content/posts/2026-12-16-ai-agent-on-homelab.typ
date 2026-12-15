#metadata((
  title: "AI Agent を自宅鯖に常駐させる",
  date: "2026-12-16 00:00:00 +0900",
  author: "kinoko1943",
  categories: ("server",),
  mermaid: true,
)) <frontmatter>

この記事はTUT Advent Calendar 2026 16日目の記事です。 昨日は#link("https://note.com/kar_ust_t")[kar] さんの「#link("https://note.com/kar_ust_t/n/nfd877ef6d256")[DDJ-FLX4より安くDJ機材を揃えよう！]」でした。 DJ機材って普通のオーディオインターフェースより端子がいっぱいついてて楽しそう(小並感)。

#quote(block: true)[
この記事はLLMで外枠を作ってから書いたのであとで修正するかもしれません。
]

== はじめに
<はじめに>
ブラウザから自宅鯖上で動作しているDeepSeek Harness (dsh) に接続できるようにしました。用途としてはhermes や OpenClaw と同じですが、カスタマイズ性が高そうなのでこのハーネスを選びました。

#link("https://grok.com/product/bot")[Grok Bot], #link("https://openai.com/ja-JP/index/introducing-dots/")[dots], #link("https://muse.ai/")[Muse] などの常時稼動型エージェントが多く発表されるようになってきて使いたいけどプラン契約してないな\~ と思っていたので自分でやってみようと考えてやってみました。(筆者はclaude max 5x とchatGPT Plus とGoogle AI Pro 学割を契約中だった。) これの構築後はchatGPT Plus を解約してopencode Go をこのハーネスに繋げて使うのがメインの検索手段になっています。

```mermaid
flowchart TB
  user["ブラウザー<br/>(外出先・自宅)"]
  subgraph cf["Cloudflare"]
    access["Access<br/>cloudflare account"]
    edge["Tunnel の入口<br/>dsh.k13a.org"]
  end
  subgraph home["自宅"]
    router["NEC IX2215<br/>WiFi向け 10.0.0.0/24 と<br/>server 10.0.100.0/24 をVLAN"]
    subgraph cluster["Proxmox クラスター k13a"]
      www["www<br/>既存の Proxmox VE<br/>10.0.100.50"]
      subgraph nas["nas : TX1330 M3"]
        nasip["Proxmox VE 9.2<br/>10.0.100.200"]
        ct200["CT 200 smb<br/>Samba<br/>10.0.100.210"]
        subgraph vm220["VM 220 arch-lts"]
          cfd["cloudflared"]
          vmip["Arch Linux<br/>10.0.100.220"]
          dsh["dsh web<br/>127.0.0.1:3080"]
          cfd -->|"http://localhost:3080"| dsh
        end
      end
      www -.-|"corosync"| nas
    end
  end
  llm["LLM の API<br/>(opencode-go ほか)"]

  user -->|"HTTPS"| access --> edge
  cfd ==>|"外向きに張る<br/>Tunnel"| edge
  dsh -->|"HTTPS"| llm
  router --- cluster
```

カスの図で分かりにくいですが、cloudflare Tunnel を張って、dsh.k13a.org として公開しています。図にもあるように中古サーバー (Fujitsu PRIMERGY TX1330 M3) を購入してセットアップしました。

作業の多くはclaude に任せました。自分でめっちゃやったのは物理的なものとArchインストールくらいです。

== 中古の TX1330 M3 がよく分からない
<中古の-tx1330-m3-がよく分からない>
#image("/assets/img/homelab-agent-tx1330m3.jpg", alt: "TX1330 M3")

中古の TX1330 M3 は普通に届いたのですが、映像出力がVGAだけで対応しているディスプレイ・変換ケーブルを持っていなかったので#link("https://amzn.asia/d/02mlLZkH")[変換ケーブルを購入しました]。しかし、この商品は対応していないか壊れているっぽいので返品して、まともそうな#link("https://amzn.asia/d/0etvsA4Q")[SANWA SUPPLYのコンバータ]を購入しましたが、待てなかったので別の手段でセットアップをしました。

画面が無いので一旦claude に言われたiRMC S4 で状態を見ることにしました。mac からUSB LAN 経由で背面の管理ポートに接続してインターネット共有すると#link("https://support.sakura.ad.jp/manual/sds/mainte/pdf/irmc-s4-ug-jp.pdf#page=130")[これ]みたいなものをブラウザの`192.168.2.2`で開くことができます。

イベントログをclaude に読ませるとCMOS 電池とメモリを刺す位置が違っていたみたいなので電池は新品に交換、メモリは刺し直してBIOS Text console でセットアップを続けました。

=== BIOS Text Console でProxmox インストール
<bios-text-console-でproxmox-インストール>
BIOSの画面をシリアルポートで見るには`Console Redirection` のBIOS Text の設定を変更する必要があります。これを有効にして、`Serial 1 Multiplexer` を `System` から `iRMC S4` にしました。 BIOSは`ssh admin@192.168.2.2` に接続すると見られます。パスワードは初期設定ならadmin です。

#image("/assets/img/homelab-agent-bios-console.jpg", alt: "BIOS")

#image("/assets/img/homelab-agent-bios.jpeg", alt: "BIOS American Megatrends")

claude も見えるようにするためにtmux セッションを作ってログインしました。

== Proxmox VE を入れる
<proxmox-ve-を入れる>
=== claude でセットアップをする
<claude-でセットアップをする>
tmux でsshを開いているのでclaude が読んで操作するのは簡単みたいです。面倒だったのと、HDDのセットアップで失敗していた(1敗)ので全部任せてみることにしました。

ここからやることはPCの前でCoTと稀に出る承認プロンプトをチェックしてOKするだけです。こっちが触るとclaude に怒られます.\.\.

#image("/assets/img/homelab-agent-claude-prompt.jpg", alt: "claude")

終わったらBIOS Text console でログイン、ssh だけできるように設定しておいてcluster 作成できるようにしてもらいます。

自宅鯖でproxmoxを使うなら当然(?) subscriptionは購入していないのでリポジトリを `pve-no-subscription` に切り替えて `apt full-upgrade` をします。これで別のproxmox とバージョンが揃うのでclusterにできます。

cluster の設定はWebUIのDatacenter からCluster のタブを選んでポチポチしていくと簡単にできます。ただこれで繋げておくと片方が落ちたときに過半数が取れずに設定変更ができなくなるので注意が必要らしいです。

#image("/assets/img/homelab-agent-proxmox-cluster.jpg", alt: "cluster")

ただし自分の場合は2段階認証を有効にしていたのでこの画面からは設定できず、`pvecm add` コマンドから参加させました。

```sh
pvecm add pve.k13a.org --link0 10.0.100.200
```

=== データ用のプールを作る
<データ用のプールを作る>
ディスクは日立の 1.2TB x2 と東芝の 600GB x4 を購入していたので前者でRAID 1、後者でRAID 10 を作ろうと思っていたのですが、日立のディスクが専用のファームウェアっぽいもので書き込みが正常にできなかったので一旦置いておき、東芝のものだけセットアップを続けました。

```
zpool create -o ashift=12 -O compression=lz4 storage mirror <disk1> <disk2> mirror <disk3> <disk4>
```

```mermaid
flowchart LR
  card["PRAID CP400i<br/>JBOD で使う"]
  subgraph rpool["rpool (ZFS mirror)"]
    a1["東芝 300GB"]
    a2["東芝 300GB"]
  end
  subgraph storage["storage (ZFS mirror x2 = RAID10)"]
    b1["東芝 600GB"]
    b2["東芝 600GB"]
    b3["東芝 600GB"]
    b4["東芝 600GB"]
  end
  card --> rpool
  card --> storage
  rpool --> pve["Proxmox VE 本体<br/>local-zfs"]
  storage --> share["storage/share<br/>quota 800G → CT 200 の Samba"]
  storage --> vm["storage/vm<br/>→ VM 220 の 128GB ディスク"]
```

== Arch Linux の VM を作る
<arch-linux-の-vm-を作る>
ネットワーク分離、セキュリティの面からDeepSeek Harness はVM の中で常駐させたほうがいいなと思っていたので専用のVMを立てます。

=== VM のディスク置き場と構成を作る
<vm-のディスク置き場と構成を作る>
データ用プール `storage` の下に `storage/vm` を作り、Proxmox のストレージとして登録します。

```bash
zfs create storage/vm
pvesm add zfspool storage-vm --pool storage/vm --content images,rootdir --sparse 1 --nodes nas
```

あわせて、ファイル共有の `storage/share` に `zfs set quota=800G storage/share` をかけました。VM のディスクは使った分だけ容量を確保する sparse なので、共有のデータがプールを使い切ると、VM の中で書き込みが失敗します。

VM 220 `arch-lts` を作りました。構成は次の通りです。

#table(
    columns: 2,
    align: (auto,auto,),
    table.header([項目], [値],),
    table.hline(),
    [マシン], [q35],
    [ファームウェア], [OVMF（no Secure Boot）],
    [CPU], [host],
    [ディスク], [virtio-scsi-single、`storage-vm` に 128G、`discard=on`、`iothread=1`],
    [NIC], [virtio、`vmbr0`],
    [QEMU guest agent], [有効],
)

Secure Boot を切ったのは、Arch Linux の ISO に Secure Boot の署名が無いためです。Ubuntu のisoなどならありますが普通は切ったほうがいいです。

CPU とメモリは、実際に使いながら段階的に増やしました。最初は 2 コア・4GiB で始め、dsh を入れた日に 4 コア・8GiB に上げ、あとで 6 コア・16GiB まで増やしました。

=== Arch Linux をインストールする
<arch-linux-をインストールする>
Arch Linux は趣味なので自分でインストールしました。いつも参考にしているのは、archlinux.org の #link("https://wiki.archlinux.org/title/Installation_guide")[Installation guide] と、Qiita の#link("https://qiita.com/Hayatann/items/09c2fee81fcb88d365c8")[「オレオレArchLinuxインストール方法」]\@Hayatannです。

出来上がった VM の中の構成は次の通りです。

#table(
    columns: 2,
    align: (auto,auto,),
    table.header([項目], [値],),
    table.hline(),
    [カーネル], [`linux-lts`（6.18 系）],
    [パーティション], [`/dev/sda1` 1G の ESP を `/boot` に、`/dev/sda2` 127G を `/` に],
    [ファイルシステム], [btrfs（サブボリュームなし、`discard=async`）],
    [ブートローダー], [GRUB],
    [ネットワーク], [NetworkManager、アドレスは DHCP の固定割り当てで 10.0.100.220],
)

=== zram を入れて zswap を止める
<zram-を入れて-zswap-を止める>
最後に、swap として zram を足し、zswap を切りました。Arch Linux のカーネルは zswap を既定で有効にしており、zram と一緒に使うと干渉するためです。

`/etc/systemd/zram-generator.conf` を次の内容で作りました。

```ini
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
```

`/etc/default/grub` の `GRUB_CMDLINE_LINUX_DEFAULT` に `zswap.enabled=0` を足し、`grub-mkconfig -o /boot/grub/grub.cfg` して再起動しました。

== DeepSeek Harness を入れて常駐させる
<deepseek-harness-を入れて常駐させる>
VM の土台ができたので、主役の DeepSeek Harness（dsh）を入れて常駐させます。dsh は npm のパッケージ `@deepseek-ai/dsh` として配布されており、今回は `0.2.2-rc.1` を入れました。

=== インストールと設定
<インストールと設定>
依存パッケージを pacman で入れました。dsh 0.2.2-rc.1 は node.js ≥ 24.9.0 です。`bubblewrap` はサンドボックスに使われます。

```bash
sudo pacman -S --needed nodejs npm bubblewrap jq tmux
```

dsh 本体はシステム全体には入れず、ユーザー領域にバージョンを固定して入れました。dsh のプラグイン管理は pnpm を使うため、同じやり方で `~/.local/opt/dsh/pnpm` に pnpm も入れています。

```bash
npm install --prefix ~/.local/opt/dsh/cli --save-exact @deepseek-ai/dsh@0.2.2-rc.1
```

設定は `~/.dsh/profiles/web/cordis.patch.yml` に書きます。同じ `id` の行を書くと、その行の設定がまるごと置き換わる仕組みです。最終的な設定は `dsh --dump-config` で確認できます。

このファイルでは、まず既定のモデルをプロバイダー `opencode-go` の `deepseek-v4.1-flash` に変えました。API key は設定ファイルに直接書かず、`OPENCODE_API_KEY` のような環境変数の名前だけを書いています。あわせて、`session-log-deepseek` と `plugin-package-inventory-deepseek` を `enabled: false` にしました。このバージョンは既定で、セッションのイベントと入っているプラグインの一覧を DeepSeek への要求に付けて送信するためです。さらに、起動時の環境変数に `DSH_TELEMETRY_DISABLED=1` を渡して OpenTelemetry も止めました。

=== SSH ポート転送での動作確認
<ssh-ポート転送での動作確認>
dsh を起動すると、`127.0.0.1:3080` だけで待ち受け、token の付いた URL を 1 行表示します。token が無い要求には 401 を返し、`--host` にワイルドカードは指定できません。

公開する前に、まずは SSH のポート転送で動作確認しました。

```bash
ssh -N -L 127.0.0.1:13080:127.0.0.1:3080 arch-lts
```

ポート転送経由で Web UI を開き、bash の実行（`uname -r` など）と `web_fetch https://example.com` をエージェントに依頼しました。どちらも問題なく通ることを確かめられたので、次の常駐化に進みます。

=== systemd での常駐化と URL の通知
<systemd-での常駐化と-url-の通知>
最初は tmux の中で起動スクリプトを手で動かしていましたが、これでは VM を再起動するたびに手動で起動し直す必要があります。そこで、`~/.config/systemd/user/dsh-web.service` を作り、systemd のユーザーサービスとして常駐させました。

```ini
[Unit]
Description=DSH web server (loopback 3080, notifies URL to Discord)
After=network-online.target

[Service]
ExecStart=%h/.local/opt/dsh/start-web.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
```

サービスを有効にし、あわせて `loginctl enable-linger` を実行しました。

```bash
systemctl --user enable --now dsh-web.service
sudo loginctl enable-linger $USER
```

`--user` のサービスは、そのユーザーがログインするまで起動しません。`loginctl enable-linger` を実行しておくと、OS の起動時にユーザーのサービスマネージャーが立ち上がり、誰もログインしなくても dsh が起動します。

もう 1 つ対処が要るのが token です。dsh は起動のたびに 32 バイトの乱数から token を作り、これを固定する設定を持ちません。そのため、再起動のたびに新しい URL が必要になります。

そこで、起動スクリプト `start-web.sh` の最後で dsh の標準出力を小さなシェルスクリプトに流し、`dsh web: https://…` の行を見つけたら、その URL を Discord の webhook に送るようにしました。 webhook側ではURL を `<` と `>` で囲んでおかないとDiscordがリンクのプレビューのためにアクセスしてくるので気をつけましょう。

=== 記憶プラグイン
<記憶プラグイン>
会話をまたいで記憶を残せるよう、記憶のプラグインとして MemOS（`@memtensor/memos-local-plugin`）を入れました。バージョンは `2.0.21-beta.1` です。このバージョンだけが dsh `0.2.2-rc.1` に対応しています。

最初は軽量モードで使い、記憶ができているのか動作確認をしました。具体的にはあるセッションで合言葉を伝えて新しいセッションでその合言葉を尋ねました。VMを再起動したあとのセッションでも同じように答えられたので記録できていそうです。

#image("/assets/img/homelab-agent-memos-check.jpg", alt: "memOS check")

内部モデルにはopenrouter/deepseek-v4.1-flash を使っています。opencode Go では出力にjsonを強制できないっぽいです。


== Cloudflare Tunnel と Access で外に出す
<cloudflare-tunnel-と-access-で外に出す>
外出先のブラウザーから dsh を開けるようにするため、ルーターにポートの転送を作らずに外へ公開する構成を採りました。使ったのは Cloudflare Tunnel です。Cloudflare Tunnel は、自宅の側から Cloudflare に向けて接続を張り、その接続の中を外からの要求が戻ってくる仕組みです。自宅の側で待ち受けるポートを外に開けずに済みます。

=== cloudflared を入れて Tunnel を張る
<cloudflared-を入れて-tunnel-を張る>
`cloudflared` は Arch Linux の extra リポジトリにあるため、pacman で入れました。

```
sudo pacman -S cloudflared
```

Tunnel は Cloudflare のダッシュボードで作成しました。ダッシュボードが表示する手順に従って `cloudflared service install` を実行すると、systemd の unit が作られます。

#image("/assets/img/homelab-agent-cloudflared-status.jpg", alt: "cloudflared")

このとき `cloudflared service install` は、自分で自分を更新する `cloudflared-update.timer` も一緒に作るのでこれは止めておきます。

```
sudo systemctl disable --now cloudflared-update.timer
```

続けてダッシュボードで、公開するホスト名 `dsh.k13a.org` と、転送先の `http://localhost:3080` を登録しました。通常は`dsh.k13a.org` へのDNSレコードは自動で作られます。

=== Cloudflare Access でログイン
<cloudflare-access-でログイン>
Cloudflare Access でTunnel へのアクセス制御をします。今回の環境は外部からアクセスされると私のopencode Go の利用枠が溶かされてしまうので必ず設定しなければなりません。設定は、種類が Self-hosted のアプリケーションで、対象は `dsh.k13a.org` のホスト全体としました。ログインの方法には Cloudflare のアカウント（Cloudflare identity provider）を選び、ポリシーは Allow としたうえで、Include に `<自分のメールアドレス>` 、Require に Login Methods = Cloudflare を入れました。

#image("/assets/img/homelab-agent-cloudflare-access.jpg", alt: "access")

このポリシーを Tunnel 側に反映する際、AUD tag を入れたあとに Enter を押して確定しないと保存されないことに気づかずに20分くらい迷走していました。

#image("/assets/img/homelab-agent-tunnel-access.jpg", alt: "Tunnel with Access")

=== dsh の起動フラグにURLを追加
<dsh-の起動フラグにurlを追加>
```
dsh --profile web --no-open --public-url https://dsh.k13a.org/ --trusted-host dsh.k13a.org
```

dsh は、Host ヘッダーが loopback でも `--trusted-host` でもない要求を 403 で拒否するため、この指定を省くと外からの要求が通らなくなります。

```mermaid
sequenceDiagram
  autonumber
  participant B as ブラウザー
  participant A as Cloudflare Access
  participant T as cloudflared (VM 220)
  participant D as dsh (127.0.0.1:3080)
  B->>A: https://dsh.k13a.org/
  A-->>B: 未認証なら 302 でログイン画面へ
  B->>A: Cloudflare アカウントでログイン
  A->>T: JWT を付けて Tunnel へ流す
  T->>T: JWT の team と AUD を検証
  T->>D: http://localhost:3080 (Host: dsh.k13a.org)
  D->>D: Host が trusted-host にあるか
  Note over D: 無ければ 403 forbidden
  D->>D: 署名つき cookie があるか
  Note over D: 無ければ 401 (初回は token 付き URL で入る)
  D-->>B: 画面と API
```

Cloudflare のログインを通すのであれば、dsh 自身の起動URLは要らないので消そうと思いましたが、これは消せませんでした。

ただ、Cloudflare Access が守ってくれるのはインターネットからの経路だけで、VM の中やVPN越しにアクセスされると届いてしまうのと(そうなってたら終わりですが...) dsh 自身からも認証なしならフリーでアクセスできます。それを守るためにも少し手間ですがDiscord Webhook での認証URL配信にしています。

== エージェントを家の LAN から切り離す
<エージェントを家の-lan-から切り離す>
本来は先にやっておくべきですが、エージェントから家の中の通信が見放題なのはちょっと良くないのでproxmox側で制御します。

#quote(block: true)[
実際はサーバー群でVLANを切っているので他のサーバー、ACLで行けるデスクトップPCのTCP ポートくらいしかアクセスできません。
]

=== Proxmox のファイアウォールで閉じる
<proxmox-のファイアウォールで閉じる>
対策には、Proxmox のファイアウォールを VM 220 の NIC にかける形を選びました。

専用の VLAN を切ってルーターの ACL で分ける案もありましたが、ルーターの設定を変えるのが面倒なのと、IX2215から長いLANケーブルを引くのが面倒だったからです.\.\.

`/etc/pve/firewall/220.fw` に書いたルールの方針は次の通りです。

- 入ってくる通信は既定で DROP にする。SSH だけを、家のセグメントと踏み台のホストから許す
- 出ていく通信は、DHCP、DNS サーバーである `10.0.100.70` の 53 番、およびインターネットを許す
- `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`、`100.64.0.0/10`、`169.254.0.0/16`、マルチキャスト、ブロードキャストへの送信は REJECT する
- `macfilter` と `ipfilter` で MAC アドレスと IP アドレスの詐称を止める。ルーター広告の送信も止める

=== IPv6 を全部止める
<ipv6-を全部止める>
最初は、グローバルアドレスと ULA だけを止めるつもりでしたが、リンクローカルアドレスでアクセス可能なこと、上流からのグローバルIPv6の割り振りがいつ変わるか分からないということで諦めました。

Proxmox の ipset は `/0` を受け付けないため、`::/1` と `8000::/1` の 2 つに分けて全体を表しています。VM でも NetworkManager で IPv6 を無効にしました。

適用後に確認すると、ルーター、Proxmox 2 台の管理画面と SSHは全て届かなくなりました。一方で、DNS、`1.1.1.1:443`、LLM の API などインターネットにはIPv4で届くことが確認できました。

```mermaid
flowchart LR
  vm["VM 220 arch-lts<br/>dsh とエージェント"]
  subgraph ok["届く"]
    dns["DNS 10.0.100.70:53"]
    inet["インターネット (IPv4)<br/>LLM の API, npm, GitHub"]
  end
  subgraph ng["届かない (REJECT)"]
    r["ルーター IX2215"]
    p["Proxmox の管理画面と SSH<br/>(www, nas)"]
    s["Samba (CT 200)"]
    o["そのほかの 10/8, 172.16/12, 192.168/16"]
    v6["IPv6 全部"]
  end
  vm --> dns
  vm --> inet
  vm -. "x" .-> r
  vm -. "x" .-> p
  vm -. "x" .-> s
  vm -. "x" .-> o
  vm -. "x" .-> v6
```

最後に、クラスター全体のファイアウォールを有効にした際の副作用にも触れておきます。有効にすると、ホストの `bridge-nf-call-iptables` が 1 に変わるので、VM 220 だけでなく同じブリッジを通るほかのゲストの通信も iptables を通るようになります。

== 追加したpluginなど
<追加したpluginなど>
=== arXiv の論文を対訳で読む
<arxiv-の論文を対訳で読む>
#link("https://github.com/koh11235813/sarashina-arxiv-mcp")[sarashina-arxiv-mcp]

dsh に arXiv の URL を渡すと、論文を段落ごとに日本語に訳し、英語と日本語を並べた HTML を作るようにしました。出来上がった HTML は dsh の右ペインでそのまま読めます。画面上で `b`、`j`、`e` のキーを押すと、対訳、日本語、英語の表示を切り替えられます。

実装では、論文を取り込んで訳す既存のライブラリ `sarashina-arxiv-rag` には手を入れず、その隣に stdio の MCP サーバー `sarashina-arxiv-mcp` を作りました。dsh への登録は `cordis.patch.yml` に MCP クライアントの行を 1 つ足すだけで再起動は必要ありません。

dsh は MCP の子プロセスに、名前に `KEY` を含む環境変数を渡さないため、翻訳 API の key が届きませんでした。これは子プロセスの側で `.env` を読むようにして回避しました。

#image("/assets/img/homelab-agent-sarashina-arxiv-mcp.jpeg", alt: "sarashina-arxiv-mcp")

HTML は `/tmp/arxiv.<id>.html` に生成されます。`/tmp` は tmpfs なので VM の再起動や systemd-tmpfiles の定期掃除で削除されます。場所を変えることも考えましたが、掃除する手間も増えてしまうのでこのままにしています。翻訳・RAGは`~/.cache/sarashina-client` に残るので、ページ自体は数秒で作り直せます。

=== Web 取得・検索
<web-取得検索>
エージェントが外部の有料 API を使わずに、Web ページの取得、巡回、検索を行えるようにしました。Web の取得と巡回には、Firecrawl の単一バイナリバージョンである `firecrawl-local`（v0.1.1）を `cargo install` で入れました。

公式の構成は Docker Compose で Redis、RabbitMQ、PostgreSQL、Playwright の複数コンテナを立てる形です。一度はその案で進めかけましたが、途中で単一バイナリへ切り替えました。隔離した VM の中に入れるものを増やさないためです。

dsh への組み込みは、MCP ではなく dsh のネイティブなプラグインにしました。MCP 経由だとサーバーが持つ全部の道具がエージェントに見えてしまいますが、プラグインであれば見せる道具を自分で選んで登録できます。検索の宛先は、同じ VM で動かしている #link("https://github.com/sahenjp/RustXNG")[RustXNG] に向けました。RustXNG は `127.0.0.1` で待ち受けるユーザーサービスとして動かしています。

=== 自動化タスク
<自動化タスク>
dsh には決めた時間に新しいセッションか元のセッションから起動する自動化タスク機能があります。他のchat型サービスでも見られるやつです。今は毎日の`paru -Syu` とメールチェックをさせています。

`paru -Syu` はsystemd でも良いかもしれないですが、コケると怖いのでやらせています。

メールチェックは最初はIMAP3 直読み(キモい) でしていましたが、今はIMAPサーバーを持たせてコピーも取らせています。#link("https://eng-blog.iij.ad.jp/archives/38324")[いつでも Gmail から脱出できるようにメールをバックアップしておく] の記事を参考にしました。

== おわりに
<おわりに>
中古の TX1330 M3 のセットアップから始めて、Proxmox VE の上に Arch Linux の VM を作り、dsh を常駐させました。Cloudflare Tunnel と Access で `https://dsh.k13a.org` から自分だけが使える状態にし、家の LAN からは Proxmox のファイアウォールで切り離しています。

明日はいち。さんの「免停の話を含めた車の話をします。」です。 免停はマズいですね.\.\.
