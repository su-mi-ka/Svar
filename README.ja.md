# Svar 0.9.0 — AIのためのシェル言語・仕様書

Seraph's Voice, Again, Reply。

Svar は、Bashの命令・Linuxコマンド・PythonやNodeのコードを一枚に書き、依存する行は待たせ、独立する行は並べて実行するシェル言語です。実行の状態と、何を完了と言えるかをJSON Linesで返します。

解釈器は `bin/svar` 一本。Bash 5以上とcoreutilsで動き、解釈器自体はPython・Nodeに依存しません。PythonやNodeの行を実行するときだけ、その実行環境が必要です。対話型の端末やBashそのものの完全な置き換えではありません。

- 英語の仕様: [README.md](README.md)
- Windowsで見つけた不具合の報告: [windows/README.ja.md](windows/README.ja.md)
- 不具合の台帳: [docs/HOLES.md](docs/HOLES.md)
- この版の検証結果: [docs/VALIDATION.md](docs/VALIDATION.md)
- フィオのネイティブツールとの接続: [docs/TOOL.md](docs/TOOL.md)

## 1. 起動

```sh
bash bin/svar examples/superset.svar
bash bin/svar --plan examples/superset.svar
bash bin/svar --brief examples/superset.svar
bash bin/svar --as me build.sh arg1 arg2
bash bin/svar --as me -s < command.sh
bash bin/svar --again /tmp/svar.XXXXXX script.svar
bash bin/svar --help
bash bin/svar --version
```

必要な道具はBash 5以上と `mktemp`、`sha256sum`、`timeout`、`sed`、`grep`、`cmp` などのcoreutilsです。`iconv` があれば不正なUTF-8を表示から除く処理にも使います。Linux（WSLを含む）とWindowsのGit Bashで同じ解釈器を使います。

## 2. 一枚に書く

```text
#!svar
As Raphael, plz.

set -eu
mkdir -p site
printf 'alpha\nbeta\ngamma\n' > site/names.txt

names = read("site/names.txt")
host = sh("uname -s")

page = write("site/index.txt") <<END
built on {host.out}
END

sizes = names |* sh <<'END'
printf '%s has %s letters\n' "$SVAR_ITEM" "${#SVAR_ITEM}"
END

@serve(sh("test -s site/beat")) ticker = sh <<'END'
while :; do date +%s > site/beat; sleep 1; done
END
heard = ticker.read("site/beat")

wc -l < site/names.txt
cat site/index.txt
```

隣り合う素のBashの行は一つのシェルで順に走ります。名前付きの行はそれぞれ別プロセスです。`names`、`host`、`ticker` は互いを読まないので同じ波で走ります。`page` は `host` を、`sizes` は `names` を待ちます。最後のBashの塊は、その上の行全部を待ちます。

参照以外の副作用は自動で推測しません。同じファイルを書く二行などは、受け手を明示して順番を作ってください。

## 3. Bashとの関係

名乗り `As 名前, plz.` が先頭の文に無いファイルは、一つのBashスクリプトとして実行します。`--as 名前` または `SVAR_AS` が必要です。LFの通常ファイルは元のパスで起動するので、`$0` と `BASH_SOURCE[0]` はそのファイルを指します。

名乗りのあるファイルでは、名前付きの文以外の連続行をBashの塊として実行します。引用・ヒアドキュメント・複合文・行末の継続の途中は、Svar風の文字でもBashの中身です。塊の前に空行を詰めて元の行番号を保ちます。

次が互換性の範囲です。

- 標準出力は直接のBashと違いJSON Linesで包みます。子の終了コードは `code`、Svar自身の終了コードは後述の分類です。
- 標準入力はパイプまたは項目が無ければ `/dev/null`。対話型シェルではありません。
- CRLFのファイルはLFに直した写しを実行します。この場合と標準入力からの実行では、`$0` と `BASH_SOURCE` は元ファイル名を保持しません。
- 名前付きの文を挟むと別のBashの塊になります。変数・関数・`cd` の状態は次の塊へ持ち越しません。ファイル、パイプ、参照、`--in` を使います。
- Bash本体の構文エラーと実行時エラーは、その塊の実行結果です。Svarの文の事前検査とは別です。
- 引数はスクリプトの後ろに書きます。`sh`・`wsl`・Bashの塊へ `$1`、`$2`、`$@` として渡ります。`py` と `node` には渡しません。

`tests/compat.sh` は同じスクリプトをBashとSvarで実行して、出力・エラー・子の終了コードを比較します。任意のBashプログラムの完全互換を証明するものではありません。

## 4. 文の形

```text
[印] 名前 = 呼び出し                       [.again(n)]
[印] 名前 = 受け手.呼び出し
[印] 名前 = 受け手?.呼び出し
[印] 名前 = 受け手 | 呼び出し
[印] 名前 = 受け手 ?| 呼び出し
[印] 名前 = 受け手 |* 呼び出し
[印] 名前 = 受け手 ?|* 呼び出し

呼び出し = 種類("文字列")
呼び出し = 種類 <<END
...
END
```

`=` の前後には空白が必要です。`name=value` はBashの代入です。名前に空白・タブと `( ) . ? = , " @ { } < > |` は使えません。日本語は使えます。`_` は受け手のための予約名です。名前の重複と、まだ定義されていない名前への参照は実行前に拒みます。

| 種類 | 動作 |
|---|---|
| `sh` | Bashでファイルの命令を実行 |
| `wsl` / `linux` | Windowsでは `wsl.exe -e bash FILE ARGS…`。Linuxでは `sh` と同じ |
| `py` / `python` | Pythonのファイルを実行 |
| `node` / `js` | Nodeのファイルを実行 |
| `read` / `読む` | ファイルを読む |
| `say` / `声` | 文字列を返す |
| `write` / `書く` | 本文を一時ファイルへ書き、置換して読み戻す |

文字列はJSON形式のエスケープ（`\\`、`\"`、`\n`、`\t`、`\r`、`\b`、`\f`、`\/`、`\uXXXX`）です。未知のエスケープや閉じていない文字列は拒みます。

`<<END` は参照を埋めます。`<<'END'` は参照・エスケープ・字下げの書き換えをしません。終端の語は英数字と `_`、終わりの行はその語だけです。

### 結果の参照

`{名前.out}`、`{名前.err}`、`{名前.state}`、`{名前.code}`、`{名前.path}` を文字列または引用しないブロックへ埋められます。参照した行を待ってから実行します。

`out`・`err` は表示で省略されても全文を参照し、末尾のCR・LFは除きます。`path` は出力の正確なバイトを持つファイルのパスです。読む側に合わせてPOSIX・Windows・WSLのパスへ変換します。`{_.out}` などは受け手、`@verify` と `@serve` の中ではその行自身です。

埋める値を自動でシェルの引用にしません。任意のデータはパイプ・`SVAR_ITEM`・ファイルで渡してください。素のBashの塊と一行の口は参照を埋めません。

名乗りのある記術で、上で付いた名前の `{名前.out}`・`{名前.err}`・`{名前.state}`・`{名前.code}`・`{名前.path}` がBashの塊に書かれていると、走らせる前に分かるように知らせます。`--plan` と塊の声に `literal`（行番号と字）が付き、返事に一行出ます。塊の中身は一字も変えず、状態と終了コードも変えません。値が要る時は、名前付きの文（`sh("…{名前.out}…")`）か `{名前.path}` を読む形にします。

## 5. 印

| 印 | 意味 |
|---|---|
| `@idem("理由")` | 再実行してよい。理由は10文字以上。`.again(n)` と不明な結果の送り直しを許す |
| `@pure("理由")` | 外へ効かないという書き手の宣言。理由が必要。`write` には付けられない |
| `@strict` | `sh`・`wsl` に `set -euo pipefail` を付ける |
| `@timeout(秒)` | 時間切れ（124）・強制終了（137）を `unknown` とする |
| `@expect("正規表現")` | 終了0でも標準出力が一致しなければ `err` |
| `@reject("正規表現")` | 終了0でも標準出力か標準エラーが一致したら `err` |
| `@verify(呼び出し)` | 成功後に読み戻す。終了0でなければ `unknown` |
| `@in("フォルダ")` | その行の作業場所。`--in` に対して相対 |
| `@serve(呼び出し)` | 処理を起こして準備確認し、後の行のために維持する |
| `.again(n)` | `@idem` の行を成功まで最大n回追加で試す |

正規表現は `grep -E` のものです。壊れた正規表現、未知の種類・印・名前、空の命令・読み戻し、理由の無い許し、受けられない種類へのパイプなどは、一行も実行する前に終了2で止まります。

`@pure` はサンドボックスではありません。`@idem` の理由や読み戻しの内容が妥当かは書き手が決めます。`@verify` に `say`・`write` は使えませんが、`sh("true")` が意味のある検証になるわけではありません。

## 6. 並列・順番・パイプ

待つ相手の無い名前付きの行は波0。それ以外は待つ相手の一番遅い波+1です。波は声を出す順番で、壁ではありません。

行は、待つ相手（受け手・読んだ行・`@verify` と `@serve` の中で読んだ行）が全部終わり、走っている行が `SVAR_PAR` 本に満たなければ、すぐ始まります。関係の無い行や、前の波の残りは待ちません。Bashの塊は上の全部を待ち、塊の後ろの行はその塊を待ちます。声は波の順（同じ波の中は書いた順）で、その波の行が全部終わった所で出します。

- `a.call` はaの終了後、成功でも失敗でも実行します。
- `a?.call` はaが `ok` の時だけ実行します。
- `a | call` はaの標準出力全体を標準入力に渡します。
- `a ?| call` はaが `ok` の時だけ渡します。
- `skipped` の行を待つ行は `skipped` です。
- `err` や `unknown` の依存先も自動では止まりません。成功が必要なら `?.` / `?|` を明示します。

### 行ごとの並列 `|*`

`a |* sh(...)` はaの出力の空でない行ごとに実行します。`?|*` は成功時だけです。

項目は命令に埋めず、`SVAR_ITEM` と標準入力、0始まりの `SVAR_INDEX` で渡します。最大 `SVAR_PAR` 本、結果は入力順です。種類は `sh`・`wsl`・`py`・`node`。

0項目は `skipped`、`SVAR_EACH_MAX` を超えたら何も実行せず `err`。失敗があれば全体も `err`、それ以外で時間切れがあれば `unknown`。声の `items` はtotal・ok・err・unknown・not_okを返します。`.again(n)` は各項目に掛かります。

## 7. 一時的な常駐 `@serve`

処理を自身のプロセスグループで起動し、指定の確認が終了0になるまで待ちます。確認直後にも本体が終了していないかを見ます。準備ができれば `serving:true`、後の行へ進みます。

準備の締切は `@timeout`、無ければ `SVAR_SERVE_WAIT`（30秒）。確認自体にも残り時間の上限を付けます。準備前の終了と締切は `err` です。

最後にグループへTERM、残れば2秒後にKILLを送ります。通常終了以外の出口にも停止処理があり、親だけがKILLされた場合を見張る子も置きます。終わりより前にサービスが自分で終了した時は `err` と `stopped:false`、`exited` を返します。

管理するのは起こしたプロセスグループです。自分で別グループへ離れたデーモン、別OSへ起こした処理、OS全体の停止まで停止を保証しません。後続処理の途中で落ちたサービスは最後に検知し、すでに行った処理は戻しません。

`@serve` はパイプと `.again` に併用できません。
準備確認が通ると、その時点までのサービスの標準出力を `@expect`、標準出力と標準エラーを `@reject` で検査します。条件に合わない場合はサービスを停止して `err` にします。条件を満たすと、起動期限の残り時間内で `@verify` を一度実行します。読み戻しに失敗すると停止して `unknown` にします。条件付きの後続行が動くのは、これらの検査が通った後です。

## 8. ファイルを書く

`write("道") <<END`、または `a | write("道")` で渡します。

1. 目的のファイルと同じフォルダへ一時ファイルを書く。
2. 目的のファイルを置き換える。既存のモードは保持し、シンボリックリンクはリンク先へ書く。
3. 読み戻したSHA-256を照合する。

合った時だけ `ok`・`verified:true`・`wrote:{bytes,sha256}` を返します。フォルダとFIFOへは書きません。複数ファイル全体のトランザクションやディスクの耐障害性の保証ではありません。

## 9. 再開 `--again`

各実行は `summary.work` に作業記録を残します。

| 前の結果 | 今回の動き |
|---|---|
| `ok` で命令・場所・引数・参照結果が同じ | 再実行せず前の結果を使う。`@verify` は今回も実行 |
| 前は成功、今の読み戻しは失敗 | `unknown`。`@idem` があれば送り直す |
| `unknown` | 読み戻せれば送らず `ok`。確認できなければ `@idem` の時だけ送り直す |
| `err`・`skipped`・仕事の中身が変わった | 通常の実行へ進む |
| 元のパスで実行する普通のBashファイル | 自分のパスや全バイトを読む可能性があるので、毎回実行 |
| Bashの塊 | 先行する行が一つでも再実行されたら再実行。後ろの行もこれに従う |
| `write` | 目的の内容が一致すれば再書き込みしない |
| `@serve` | 毎回起動 |

`reused:true` と返事で「今回」と「前回」を区別します。errも途中まで副作用を起こしている場合があります。--againはerrを再実行するため、失敗した行を確認してから使ってください。環境変数・外部ファイル・外部サービスの変化を自動で全部追う仕組みではありません。そうした結果を再利用する行には `@verify` を置くか、新しく実行してください。実行中にスクリプトを編集しないでください。

## 10. 状態と出力

| 状態 | 意味 |
|---|---|
| `ok` | 終了0で、指定された検査も通った |
| `err` | 実行か検査が失敗した |
| `unknown` | 時間切れ、または読み戻しを確認できなかった |
| `skipped` | 条件や依存により実行しなかった |

`@verify` の無い終了0は `ok` です。外への効果が自動で証明されるわけではありません。

標準出力は一行一JSONです。行ごとの声は `line`・`name`・`state`・`code`・`out`・`err`・`attempts`・`actor`・`effect`・`wave`・`started`・`ended` を持ち、必要に応じて `cwd`・`note`・`verified`・`items`・`wrote`・`serving`・`stopped`・`reused` などが加わります。

最後は `{"reply":{"text":"…"},"summary":{…}}` です。返事は完了・前の結果・未確認・失敗・未実行・停止したサービスを分けます。summaryは全体のstate、actor、shebang、impl、work、cwd、args、lines、observedを持ちます。

`--plan` は命令を実行せず、名前・種類・波・待つ名前・副作用の宣言を返します。Bashの塊に埋まらない参照があれば `literal` も返します。

### 軽い返り `--brief`

`--brief` か `SVAR_BRIEF=1` で、読む量だけを減らします。状態・終了コード・置き場のファイルは変わりません。

- `ok` でない行は、上の形のまま全部出します。
- `ok` の行は `line`・`name`・`state` と、空でない `out`・`err` を出します。`note`・`verified`・`truncated`・`items`（総数）・`attempts`（2以上）・`reused`・`serving`・`normalized`・`literal` は当てはまる時だけ出します。
- 後ろの行に読まれた `ok` の行（受け手・パイプ・`{名前.…}`・`@verify` と `@serve` の中で読まれた行）は、出力を声に載せません。置き場の中でそれを持つファイルの名を `out_file` に返します。
- 止めた常駐は `line`・`name`・`stopped` と、空でない `out`・`err` を出します。
- summaryは `state` と `work`（`--again` の時は `again` も）です。

### 大きな出力と改行

`out`・`err` は `SVAR_MAX` を超えたら頭と末尾を残し、`truncated` に総文字数・省いた文字数・全文のファイルを返します。文字数は符号点で数えます。

不正なUTF-8を表示から除いた時は `invalid_utf8:true`。正確なバイトは出力ファイルに残します。末尾のCR・LFは文字列表示と参照で除きます。

スクリプトと一行の口はCRLFだけをLFへ正規化し、単独のCRは残します。一行の口には `normalized:"crlf"` が付きます。

## 11. 終了コード

| 終了 | 意味 |
|---|---|
| 0 | `err`・`unknown` が無い（`skipped` があっても0） |
| 1 | `err` がある |
| 3 | `err` は無いが `unknown` がある |
| 2 | Svarの構文・引数が不正。命令は開始していない |
| 4 | 受け取りの照合または内部の整合性で失敗 |

4は引数の照合時なら実行前です。実行中の内部エラーで4になる場合まで「何も実行していない」と解釈しないでください。

## 12. 一行の口とWindowsの境目

```sh
svar --as NAME --len BYTES --sha256 HEX -s < command.sh
svar --as NAME --expect REGEX --reject REGEX --timeout SECONDS -c 'command'
```

`--as` は必須。`-c` の後ろに余分な引数が届いたら分割されたものとして終了4。`-s` は標準入力で読み、NULがあれば拒否します。長さとSHA-256は正規化する前の受信バイトを照合します。

Windowsの `-c` は照合無しで8,185バイト以上なら拒否します。ネイティブの親からの一行の口では、先頭に `--argv-sha256 HEX` も必要です。HEXは、その後ろの引数それぞれをUTF-8でNUL終端して連結したSHA-256です。照合値は境目を越える前に作ります。スクリプトファイルの起動では任意です。

推奨のハーネスは、命令と引数をファイルに置き、短く安定した起動ファイルの道だけをWindowsからMSYSへ渡す形です。書き換わった後で指紋を作っても、元との違いは分かりません。

子には `MSYS_NO_PATHCONV=1` を渡し、Windowsの実行ファイルへ渡す道は `C:/…` とします。Svar内部のCロケールは子へ漏らさず、呼び手のロケールを戻します。

## 13. 環境変数

| 変数 | 既定 | 役割 |
|---|---|---|
| `SVAR_AS` | なし | 名乗り |
| `SVAR_IN` | なし | 作業フォルダ |
| `SVAR_LANG` | ロケール | `en` / `ja`。人向けの文だけを変える |
| `SVAR_PAR` | 16 | 同時実行の上限 |
| `SVAR_MAX` | 4000 | 表示する一欄の文字数 |
| `SVAR_EACH_MAX` | 256 | 一つの `|*` の項目数上限 |
| `SVAR_SERVE_WAIT` | 30 | 準備確認の秒数 |
| `SVAR_BRIEF` | 0 | 1 で軽い返り（`--brief` と同じ） |
| `SVAR_WSL_DISTRO` | なし | WSLのディストリビューション |
| `SVAR_PYTHON` / `SVAR_NODE` | PATH | 実行するインタプリタ |
| `TMPDIR` | `/tmp` | 作業記録を作る場所 |

## 14. 検査と考え方

```sh
bash tests/test.sh
bash tests/compat.sh
bash tests/l4-io.sh
bash tests/l4-resume.sh
bash tests/l4-text.sh
bash tests/nopython.sh
bash tests/mutate.sh
```

他のコピーは `SVAR=/path/to/bin/svar` で試せます。Windowsでは本物のPowerShell・Python・NodeからMSYSへ渡す検査もあります。飛ばした検査と理由は結果に出ます。実測の数字と実行条件は [docs/VALIDATION.md](docs/VALIDATION.md) に分けます。

rye-fencesから受け取ったのは、走っていない検査を成功に数えないこと、理由の無い例外を拒むこと、過去の結果を今の実測と混ぜないことです。Svarは空の命令を拒み、許しに理由を求め、壊した写しで検査そのものも試します。

berylxから受け取ったのは、組み立てと実行を分け、依存と副作用を表し、不明な結果を送り直す前に読み戻す考え方です。

0.8.0ではBashの塊、引数、作業場所、write、出力ファイル、再開、行ごとの並列、一時サービス、英日メッセージを一つの解釈器にまとめました。古いPython実装は廃止しています。

0.9.0では、波の壁を外しました（待つ相手が終われば、関係の無い行を待たずに始まる）。軽い返り `--brief` と、Bashの塊に書かれた埋まらない参照の知らせ（`literal`）を足しました。複数の殻から同時に打つ形（24本の一行の口、8本の同時の write）も柵にしています。

ライセンスは [MIT](LICENSE) です。
