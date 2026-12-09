#!/usr/bin/env bash
# My050 24時間留守電プロジェクトのマイルストーンとIssueをGitHubに作成する。
#
# 使い方:
#   gh auth login                 # 一度だけ
#   ./scripts/bootstrap-github.sh            # 実行（dry-run ではない）
#   DRY_RUN=1 ./scripts/bootstrap-github.sh  # 何が作られるかだけ表示
#
# 既に同じタイトルのマイルストーン/Issueがある場合はスキップする（再実行しても重複しない）。

set -euo pipefail

REPO="${REPO:-spenda-agency/w22brastel}"
DRY_RUN="${DRY_RUN:-0}"
MILESTONE_TITLE="My050 24時間留守電メール通知 開通（2026-12-18）"
MILESTONE_DUE="2026-12-18T23:59:59Z"

command -v gh >/dev/null || { echo "gh CLI が必要です: https://cli.github.com/" >&2; exit 1; }

echo "== リポジトリ: $REPO"

# ---- ラベル -------------------------------------------------------------
echo "== ラベルを作成"
create_label() { # name color description
  if gh api "repos/$REPO/labels/$1" >/dev/null 2>&1; then
    echo "  skip (既存): $1"
  elif [[ "$DRY_RUN" == "1" ]]; then
    echo "  [dry-run] ラベル作成: $1"
  else
    gh api -X POST "repos/$REPO/labels" \
      -f "name=$1" -f "color=$2" -f "description=$3" >/dev/null
    echo "  created: $1"
  fi
}
create_label "phase:12-09"  "d73a4a" "12/09に着手するタスク"
create_label "phase:12-10"  "fbca04" "12/10〜12/15の準備タスク"
create_label "phase:12-16"  "0e8a16" "12/16 現地作業"
create_label "phase:12-17"  "1d76db" "12/17〜12/18 テストと判定"
create_label "plan:A"       "5319e7" "Android常駐構成"
create_label "規約確認"      "b60205" "規約・契約まわりの確認。ブロッカーになりやすい"
create_label "運用"          "c5def5" "開通後の運用タスク"

# ---- マイルストーン ------------------------------------------------------
echo "== マイルストーンを作成"
MS_NUM="$(gh api "repos/$REPO/milestones?state=all&per_page=100" \
  --jq ".[] | select(.title == \"$MILESTONE_TITLE\") | .number" 2>/dev/null | head -n1 || true)"

if [[ -n "${MS_NUM:-}" ]]; then
  echo "  skip (既存): #$MS_NUM $MILESTONE_TITLE"
else
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "[dry-run] マイルストーン作成: $MILESTONE_TITLE (due $MILESTONE_DUE)"
    MS_NUM="0"
  else
    MS_NUM="$(gh api -X POST "repos/$REPO/milestones" \
      -f "title=$MILESTONE_TITLE" \
      -f "due_on=$MILESTONE_DUE" \
      -f "description=日暮里オフィスのMy050着信を24時間留守電で受け、analytics@spenda-c.com へメール通知する。" \
      --jq '.number')"
    echo "  created: #$MS_NUM"
  fi
fi

# ---- Issue --------------------------------------------------------------
echo "== Issueを作成"

existing_titles="$(gh api "repos/$REPO/issues?state=all&per_page=100" --jq '.[].title' 2>/dev/null || true)"

create_issue() { # title labels body
  local title="$1" labels="$2" body="$3"
  if grep -Fxq "$title" <<<"$existing_titles"; then
    echo "  skip (既存): $title"
    return 0
  fi
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "[dry-run] Issue作成: [$labels] $title"
    return 0
  fi
  local args=(-X POST "repos/$REPO/issues"
    -f "title=$title"
    -f "body=$body"
    -F "milestone=$MS_NUM")
  local IFS=','
  for l in $labels; do args+=(-f "labels[]=$l"); done
  gh api "${args[@]}" --jq '"  created: #\(.number) \(.title)"'
}

create_issue "01. ブラステルへ規約確認を送る（事業所での利用可否）" "phase:12-09,規約確認" \
'My 050 の利用規約は禁止事項に「事業所等の電話番号としての利用」を明記している。
本プロジェクトの用途が該当するかを確認する。**本プロジェクト最大のクリティカルパス。**

- [ ] docs/02-規約リスクと確認事項.md の文面テンプレでブラステルへ送信
- [ ] 併せて「SIPアカウント情報を他社SIPアプリに登録してよいか」も質問する
- [ ] 回答を docs/02 の「回答記録」表に追記する
- [ ] NGなら D1=(c) として Plan C（法人向けサービス）へ切り替える

手順: `docs/02-規約リスクと確認事項.md`
根拠: `docs/99-出典.md`'

create_issue "02. AGEETへ商用利用と留守電仕様を問い合わせる" "phase:12-09,規約確認,plan:A" \
'無償版AGEphoneは公式に「商用利用不可」と明記されている。商用可エディションで
留守番電話が使えるかを確認する。録音ファイルの保存先も併せて聞く。

- [ ] docs/02 の文面テンプレでAGEETへ送信
- [ ] 質問: 商用版での留守電可否 / 録音ファイルの保存先パスと形式 / 応答秒数 / アナウンス差し替え可否 / PUSH非対応SIPへの直接登録
- [ ] 回答を docs/02 の「回答記録」表に追記
- [ ] 商用版で留守電が使えない場合、代替の留守電対応SIPアプリを調査するIssueを立てる

手順: `docs/02-規約リスクと確認事項.md`'

create_issue "04. My050マイアカウントで残高・転送設定・SIP情報を確認する" "phase:12-09,plan:A,plan:B" \
'Plan A / Plan B 両方の前提条件を一度に確認する。

- [ ] マイアカウントにログインできること
- [ ] 残高を確認し、3,000円程度チャージしておく（残高切れ＝発信不可＝転送不可）
- [ ] 次回の番号維持費の引き落とし日を記録
- [ ] 転送設定: 無応答転送ができるか / 転送先に050を指定できるか / 転送通話料
- [ ] **SIPアカウント情報（サーバー・ID・パスワード・ポート）を取得できるか**
- [ ] 結果を config/settings.md に記入（コミットしないこと）

> SIP情報が取れなければ Plan A は成立しない。最優先で白黒つける。

手順: `docs/03-事前準備.md` の P-2'

create_issue "05.（条件付き）Android 12以下の中古端末を調達する" "phase:12-09,plan:A" \
'> **前提**: 常駐端末は手持ちの Android 13 端末を第一候補とする。
> まず「Android 13端末でAGEphoneの留守電設定が使えるか確認する」を実施し、**NGだった場合にのみ**本Issueを実施する。

- [ ] 上記の実機確認が NG であることを確認する
- [ ] 中古購入（3,000〜8,000円前後）
- [ ] **OS条件: Android 9〜12**（AGEphone Android版の正式対応。13以降は公式対応表に記載なし）
- [ ] タブレット・ガラホは不可
- [ ] USB充電器・ケーブル・置き台も用意する
- [ ] 機種とOSバージョンを config/settings.md に記入

手順: `docs/03-事前準備.md` の P-3'

create_issue "15. Android 13端末でAGEphoneの留守電設定が使えるか確認する" "phase:12-09,plan:A" \
'**最優先（30分・費用0円）。端末を買い足すかどうかがこれで決まる。**

AGEETの公式対応表は Android 9〜12（2023年3月22日現在）で、Android 13以降の記載はない。
ただし「動作しない」とも書かれておらず、表が3年以上更新されていないため実機で確かめる。

- [ ] 手持ちのAndroid 13端末にGoogle PlayからAGEphone（無償版）をインストール
- [ ] `高度な設定 > 一般 > 着信時の動作` に **[留守番電話] の選択肢があるか** ← 本丸
- [ ] `高度な設定 > 一般 > 電源管理 > [アプリの動作とWi-Fi接続を維持する]` があるか
- [ ] アプリが落ちたりしないか
- [ ] 結果をこのIssueに記録する

この時点ではSIPアカウントがないので発着信はできない。**設定項目が存在するかだけ**を見る。

手順: `docs/08-必要アカウントと取得フロー.md` の STEP 0'

create_issue "16. 常駐端末用のGoogleアカウントを作成する" "phase:12-09,plan:A" \
'有料アプリ（MacroDroid Pro、AGEphoneの有償機能）は**購入したGoogleアカウントに紐づく**ため、
個人アカウントで買うと担当者交代時に復元できなくなる。

- [ ] 会社で管理できる新規Googleアカウントを作成
- [ ] 2段階認証を有効にする。復旧用の電話番号・メールは会社で管理できるものにする
- [ ] ID/パスワードを社内のパスワード管理ツールに保管
- [ ] config/settings.md には「保管場所」だけを記入する（値は書かない）

手順: `docs/08-必要アカウントと取得フロー.md` の2章'

create_issue "07. メール送信経路を確保してテスト送信する" "phase:12-10,plan:A" \
'**見落とすと12/16が無駄になる。** MacroDroidから analytics@spenda-c.com へ送る経路を先に確保する。

- [ ] 送信元アカウントを決める
- [ ] Google Workspace でアプリパスワードが許可されているか確認（組織ポリシーでブロックされていることがある）
- [ ] 不可なら代替（Webhook / SMTPリレー / 共有インテント）を決める
- [ ] 決めた経路でテスト送信し、analytics@spenda-c.com に届くことを確認
- [ ] 迷惑メールに入らないか確認。入るなら受信側で許可設定

手順: `docs/03-事前準備.md` の P-4'

create_issue "08. 常駐端末を事前セットアップする（オフィス外で実施）" "phase:12-10,plan:A" \
'12/16に現地でやることを「つないで置くだけ」にするための作業。

- [ ] 初期化・OSアップデート適用後に自動更新をOFF
- [ ] 画面ロックなし/固定PIN、スリープを長く、Wi-Fi省電力OFF
- [ ] AGEphoneをインストールしMy050のSIPアカウントを登録
- [ ] 高度な設定 > 一般 > 着信時の動作 = [留守番電話]、応答秒数 15〜20秒
- [ ] 高度な設定 > 一般 > 電源管理 > [アプリの動作とWi-Fi接続を維持する] を有効
- [ ] **AGEphone と MacroDroid を電池最適化から除外、省電力モードOFF、メーカー独自の省電力機能OFF**
- [ ] MacroDroidのマクロを作成（config/macrodroid-マクロ設計.md）
- [ ] マクロをエクスポートしてバックアップ

手順: `docs/03-事前準備.md` の P-5 / `config/macrodroid-マクロ設計.md`'

create_issue "09. 事前テスト T-01〜T-05 を実施する" "phase:12-10,plan:A" \
'現地で初めて試すのを避ける。オフィス外（自宅など）で通しておく。

- [ ] T-01 SIP登録
- [ ] T-02 留守番電話の自動応答と録音
- [ ] T-03 メール通知が analytics@spenda-c.com に届く
- [ ] T-04 録音ファイルの添付（読めない場合はマクロ2へ切り替え）
- [ ] T-05 画面消灯10分後の着信
- [ ] 録音ファイルの保存先パスを config/settings.md に記入

手順: `docs/05-受入テスト.md`'

create_issue "10. 現地作業の段取りを確定する" "phase:12-10" \
'- [ ] 入館方法・鍵・立ち会い者を確定
- [ ] 個室内の電源コンセントの位置を確認
- [ ] **Wi-FiのSSIDとパスワードを事前に入手**
- [ ] オフィスのWi-FiがVoIP/SIPを制限していないか確認
- [ ] テスト発信用の電話（My050以外）を手配
- [ ] 持ち物リストを確認

手順: `docs/03-事前準備.md` の P-7'

create_issue "11. 12/16 日暮里オフィスで設置・設定・疎通テストを行う" "phase:12-16,plan:A" \
'所要 90〜120分。

- [ ] S-1 設置（電源・固定・設置場所）
- [ ] S-2 Wi-Fi接続
- [ ] S-3 SIP登録確認 ＋ 050-6868-0000 へ発信テスト
- [ ] S-4 留守電設定の最終確認
- [ ] S-5 疎通テスト T-01〜T-08
- [ ] S-6 貼り紙・設定値の記録・写真
- [ ] テスト結果を docs/05-受入テスト.md に記入してコミット

> SIP登録が通らない場合は粘らず Plan B へ切り替える判断をする。

手順: `docs/04-当日手順-1216.md`'

create_issue "12. 24時間連続稼働テスト（T-09）を実施する" "phase:12-17,plan:A" \
'12/17 の朝・昼・夕・夜の4回、外部から発信して放置する。

- [ ] 4回すべてで留守電が応答すること
- [ ] 4回すべてで analytics@spenda-c.com にメールが届くこと
- [ ] **取りこぼし0件であること**
- [ ] 結果を docs/05-受入テスト.md の T-09 表に記入

手順: `docs/05-受入テスト.md`'

create_issue "13. 開通判定を行う（12/18）" "phase:12-17" \
'- [ ] 必須テスト（T-01/02/03/05/07/09）がすべて合格しているか確認
- [ ] 到達レベルを判定（L1〜L4。**L2で開通とする**）
- [ ] 採用方式を決定（Plan A / Plan B / 併用）
- [ ] docs/05-受入テスト.md の「最終判定」表に記入してコミット
- [ ] 未達の場合、D5（Plan Bで開通とするか期限を延ばすか）を決定

手順: `docs/05-受入テスト.md`'

create_issue "14. 死活監視（ハートビート）を設定する" "運用" \
'**留守電が静かに止まっても誰も気づかない。** これを防ぐ。

- [ ] MacroDroidに毎朝9時のハートビートメールのマクロを追加
- [ ] Gmail側で専用ラベルに振り分けるフィルタを作成
- [ ] 「朝のメールが来なかったら異常」という運用ルールを周知
- [ ] 日次/週次チェックの担当を決める
- [ ] ブラステル残高の監視（1,000円下限）とリマインダー登録

手順: `docs/06-運用と監視.md`'

echo
echo "== 完了"
echo "   https://github.com/$REPO/milestones"
echo "   https://github.com/$REPO/issues"
