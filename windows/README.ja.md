# Windows の bash で見つけた不具合

svar を作る途中で、Windows の bash（Git for Windows の Git Bash＝MSYS2 のランタイム、`wsl.exe`、Windows PowerShell 5.1 から bash へ渡す道）で見つけた不具合の記録。

方針: Windows の bash の不具合を見つけたら、全部ここで回収する。一件ごとに「どう起きるか・どこで確かめたか・svar の扱い・見張る柵」を書く。塞げない物は「塞げない」と書いて残す。

- 日付: 2026-12-12
- 測った機体: Windows 11 Pro 10.0.26200 / Git for Windows 2.55.0.windows.3（MSYS runtime 3.6.9・bash 5.3.15）/ WSL Ubuntu（bash 5.3.9）/ Windows PowerShell 5.1.26100.9818 / Python 3.14.7・3.13.12 / Node v22.23.2 / Claude Code 2.1.337
- svar の仕様は [../README.ja.md](../README.ja.md)

## 0. 先に一枚で

- Windows のネイティブのプロセス（Python・Node・PowerShell など）から Git Bash（MSYS の exe）へ渡した引数は、**黙って五つの形で変わる**: 8,186 字で切れる・`*` `?` `[]` `{}` `~` が展開される・改行で割れる・引用符とバックスラッシュが化ける・`@名前` がファイルの中身に差し替わる。どれも終了コードは変わらない。
- いちばん重いのは長さ。命令の後ろ半分が消えたまま、**終了 0** で返る（#1）。
- 原因は msys2-runtime 3.6.9 のソース（`winsup/cygwin/dcrt0.cc`・`glob.cc`）まで降りて確かめた。上限が `8192 − MB_CUR_MAX` であることは、「子のロケールを変えると上限が動く」という予言を先に書いてから測って確かめた（C で 8,191、UTF-8 で 8,186）。
- 人間は bash に 8,000 字も打たないので、困る人はほとんどいない（ここはこちらの見立て）。AI のハーネスは普通に打ち、終了 0 を見て「全部できました」と言う。
- 避け方は一つ: **境目を越えるのは短い道だけにして、中身はファイルか標準入力で渡す**（7 章）。MSYS の bash の中から起こす分は崩れない。

## 1. 一覧

番号は台帳の番号のまま。#6 と #8 は Windows の不具合ではないが、番号を変えないために残している。

| # | 不具合 | 起きる所 | 黙るか | svar の扱い |
|---|---|---|---|---|
| 1 | 引数が 8,186 字（符号点）で切れる | ネイティブ → Git Bash | 黙る（終了 0） | 塞いだ（中身をファイルで・照らして終了 4） |
| 2 | `*` `?` `[..]` `{a,b}` `~` が展開される | ネイティブ → Git Bash | 黙る | 塞いだ |
| 3 | 改行と CR で引数が割れる | ネイティブ → Git Bash | 黙る | 塞いだ |
| 4 | 引用符が化ける・引用の中のバックスラッシュが半分になる | ネイティブ → Git Bash | 黙る | 塞いだ |
| 5 | `wsl.exe` が引数を引用せずにつなぎ直す | Windows → WSL | 黙る（40,000 字だけは大きな声） | `wsl(…)`・`--wsl` は塞いだ。Linux 側の svar を `wsl.exe` 越しに呼ぶ時は見張っていない |
| 6 | svar 0.4.0 自身の `LC_ALL=C` が子へ漏れ、子の上限が 8,191 に変わる | svar 0.4.0 | ― | 直した（0.4.1）。svar 自身の不具合 |
| 7 | MSYS の C ロケールの `[[:space:]]` が 0xA0 を含み、「ム」の途中を空白と読む | Git Bash | 黙る | 直した（空白は空白とタブだけ） |
| 8 | パイプの後ろの終了 0 で失敗が隠れる | どの bash でも | 黙る | `@expect` / `@reject`。Windows の不具合ではない |
| 9 | 囲まれていない `@名前` がファイルの中身に差し替わる | ネイティブ → Git Bash | 黙る | 塞いだ（並び全体の指紋） |
| 10 | 親のシェルが組み立てた引数は、境目で変わっても見分けられない | ネイティブ → bash → svar | ― | **塞げない** |
| 11 | PowerShell 5.1 のパイプが ASCII の外の字を `?` に変える | PowerShell 5.1 → bash の標準入力 | 黙る | 見張っていない（`--len`・`--sha256` を付ければ終了 4） |
| 12 | テキストモードの親が付けた CRLF を、`--wsl` で Linux へ渡すと `cd` が失敗する | 親 → svar `-s --wsl` → Linux | 黙る（最後の行が通れば終了 0） | 見張っていない（同上） |
| 13 | 二重引用の中の後ろの `$(…)` に CR を作る書き方があると、走る前の読みで落ちる | Git Bash 5.3.15 | 大きな声（終了 0 でない） | **塞げない**（bash 本体の読み）。svar は `err` と言う |
| 14 | `$(…)` が、出力の末尾の CR LF の CR も一緒に外す | Git Bash 5.3.15 | 黙る | 見張っていない。不具合か意図された作りかは未確認 |
| 15 | 宣言の組み込み越しの配列の代入（`local a=("$@")` など）が、要素の中の CR を落とす | Git Bash・MSYS2 の bash | 黙る | svar の中は塞いだ（引数を配列へ写さない）。利用者の台本の中は塞げない |
| 16 | `$(…)` の中に書いた `$'\r'` の CR が落ちる | Git Bash・MSYS2 の bash | 黙る | **塞げない**（bash 本体）。CR は `$(…)` の外で作る |
| 17 | 名前に `[` `]` のあるフォルダで起こした PowerShell 5.1 が、別の場所から始まる | どの親でも → PowerShell 5.1 | 黙る | **塞げない**。`Set-Location -LiteralPath` を先に打つ |
| 18 | `LC_ALL=C` の `cygpath` が、道の中の ASCII の外の字を落とす | Git Bash（MSYS） | 黙る（終了 0） | 塞いだ（道を変える時だけ UTF-8 で呼ぶ） |
| 19 | svar の中で、ネイティブの道具へ渡した `/dev/null` が書き換わらず、道具が落ちる（`curl -o /dev/null` が終了 23。出力は普通に見える） | svar → ネイティブの道具 | 黙る（出力は普通） | svar が子へ渡す `MSYS_NO_PATHCONV=1`（README 4.11）から来る。`nul` か作業の置き場のファイルを書く |
| 20 | Git Bash からネイティブの道具へ ASCII の外の字を引数で渡すと、化けて届くことがある（`curl -d` の日本語の JSON が、手元の口で別のバイトになった） | Git Bash → ネイティブの道具 | 黙る（終了 0） | UTF-8 のファイルで渡す（`curl --data-binary @ファイル`）。どこの変換で変わったかは確かめていない |

## 2. ネイティブ → Git Bash で、引数が黙って変わる（#1〜#4・#9）

Windows のプロセスには、Linux のような「引数の並び」が無い。渡るのは一本の文字（コマンドライン）だけ。親（Python の `list2cmdline` など）が並びを一本にまとめ、MSYS が `dcrt0.cc` の `build_argv` で切り分け直す。二つの決まりが食い違う所が、そのまま穴になっている。

### #1 長さ（いちばん重い）

- 何が起きるか: 引数が 8,186 字（UTF-8 のロケールの時）で黙って切れる。エラーは出ず、終了コードも変わらない。
- 仕組み: `build_argv` → `globify` → `glob()` が、語を `patbuf[MAXPATHLEN]`（8192）へ写すループ（`while (bufend - bufnext >= MB_CUR_MAX)`）で途中で止まり、残りを確かめずに `GLOB_NOCHECK` で切れた語をそのまま引数として返す。
- 対象の語: 頭が `~` の語か、`? * [ " ' ( ) { }` のどれかを含む語。空白やタブを含む引数は親が `"` で包むので、必ず対象に入る。
- 上限はロケールで動く。`build_argv` は、子の環境（`LC_ALL`・`LANG`）で `setlocale` した後に走るから。予言を先に書いてから測った:

| 子のロケール | `MB_CUR_MAX` | 上限（予言どおりに実測） |
|---|---|---|
| C・ISO-8859-1 | 1 | 8,191 |
| SJIS | 2 | 8,190 |
| EUC-JP | 3 | 8,189 |
| UTF-8 | 6 | 8,186 |

- 数えるのは符号点（`glob.cc` は一字ずつ `mbrtowi`＝`mbrtoc32` で読む）。Python から絵文字を 9,000 字渡すと、8,186 字・32,741 バイトで切れた。上限は引数ごとに掛かる。
- 本物で起きた形: PowerShell から 9,022 バイトの命令を `bash -c` に渡すと、後ろの `touch` が消えたまま終了 0（柵 `native_bash_c_silently_cut`）。別のモデルによる独立の検証でも、ASCII 9,029 バイトが 8,186 で切れ、前半だけ走って終了 0 だった。
- 見張る柵: `sh_len9000` `c_len_refuses` `c_edge_refuses` `c_ja_refuses` `native_bash_c_silently_cut` `native_svar_*` `native_*_len_hash_refused`

### #2 展開

- 空白の無い語の `*` `?` `[..]` `{a,b}` と頭の `~` は、受け取った側で展開される。
- `fail*` → `failed.log`（そのファイルがある所で）、`E[0-9]{3}` → `E[0-9]3`、`\[ERROR\]` → `[ERROR]`。
- 中括弧は `GLOB_BRACE`。`abc{def` は `abc` に、`abc{d}ef` は `abcdef` に、`a{,b}c` は二つの引数に分かれた。
- 短い引数でも起きる。svar 0.5.0 の一行の口では、`--reject 'E[0-9]{3}'` が `E[0-9]3` で届き、失敗を見逃して「できた」と言った（0.6.0 の `--argv-sha256` で塞いだ）。
- 見張る柵: `sh_glob` `c_split_refuses` `native_*_brace_*` `native_*_star_*` `native_*_bs_*`

### #3 改行と CR

- 区切りは `issep` の空白・タブ・`\n`・`\r`。Python と Node は改行だけを含む引数を包まないので、二つに割れる。頭の改行は消える。Windows PowerShell 5.1 は包むので割れなかった。
- 見張る柵: `sh_newline` `c_split_refuses` `native_py_newline_*` `native_node_newline_*` `native_ps_newline_intact_runs`

### #4 引用符とバックスラッシュ

- MS-CRT の `\"` は、引用の外では MSYS にとって逃がしではない。`"` が引用を開く。`x"y` は Python からだと `x\y` に、PowerShell 5.1 からだと `xy` になった。Node からは無事（`"` を含む引数を包むため）。`it's` は `its` になる。
- 引用の中のバックスラッシュは半分になる。n 本が ⌈n/2⌉ 本になり、`C:\\Users` は三つの親すべてで `C:\Users` になった。引用の内側では `globify`、外側では `glob` の `GLOB_QUOTE` が落とす。DOS の道（`C:\…`）でも、引用の内側では半分になる。
- 見張る柵: `sh_quotes` `c_sha_refuses` `native_*_bs2_*` `native_*_quote_*`

### #9 `@名前` の差し込み

- 囲まれていない引数（先頭の一つを除く）が `@` で始まると、後ろをファイルの名前として開き、開ければその中身をコマンドラインへ差し込む（`dcrt0.cc` 351〜356 行の条件・88 行の `insert_file`・入れ子は 10 段まで）。開けなければそのまま。
- `--as @note` は、名乗りがファイルの中身（`Raphael`）にすり替わった。`@note tail` は四つの引数になった。
- 三つの親すべてで開いていた（PowerShell では、裸の `@note` は splatting になるので `'@note'` と書いた）。
- 見張る柵: `native_*_at_*` `argv_sha_refuses`

### 親ごとの結果（本物の境目の柵で測った）

`tests/native/probe.sh` に同じ種を渡し、素の bash が受け取った引数を比べた（柵 `native_<親>_<穴>_open`）。

| 種 | Python 3.14.7 | Node v22.23.2 | PowerShell 5.1 |
|---|---|---|---|
| `E[0-9]{3}` | `E[0-9]3` | `E[0-9]3` | `E[0-9]3` |
| `fail*`（`failed.log` のある所で） | `failed.log` | `failed.log` | `failed.log` |
| `\[ERROR\]` | `[ERROR]` | `[ERROR]` | `[ERROR]` |
| 引用の中の `\\` | `\` になる | 同じ | 同じ |
| `a` 改行 `b` | 割れる | 割れる | 割れない |
| `x"y` | `x\y` | 無事 | `xy` |
| `@note tail` | 差し込まれる | 同じ | 同じ |

### `MSYS=noglob` は逃げ道にならない

`MSYS=noglob` を付けると、長さの切れ・展開・バックスラッシュの半分は止まった。ただ、改行の割れは残り、引用の扱いがかえって壊れた（`echo "a b c"` が `a` になった）。

### svar の扱い

- 記術の `sh(…)` と `wsl(…)` は、中身をファイルに書いて道だけを渡す。
- 一行の口は、`--argv-sha256`（引数の並び全体）か `--len` / `--sha256`（命令だけ）で照らし、違えば一字も走らせずに終了 4。
- ネイティブの親から一行の口を呼ぶ時は `--argv-sha256` が要る（無ければ終了 4）。
- 照らす手の無い `-c` は、Windows では 8,185 バイト以上を走らせない。

## 3. Windows → WSL（#5）

- `wsl.exe -- bash -c …` は、受け取った引数を引用せずにつなぎ直して、Linux の bash に渡す。改行で割れ（`$x` が空になる）、`python3 -c print(1)` は構文エラーになり、`echo '$HOME'` の `$HOME` は Linux の側で展開された。
- 40,000 字は `Argument list too long` で止まる。こちらは大きな声。
- `wsl.exe -e` では崩れなかった。
- svar の `wsl(…)` と `--wsl` は、中身をファイルに書いて `/mnt/…` の道だけを渡す。Linux 側の svar を `wsl.exe --` 越しに呼ぶ時は、svar から親が見えないので見張っていない（`--argv-sha256` を付ければ終了 4 になるのは実測した）。
- 見張る柵: `wsl_*`

## 4. 字と行末（#7・#11〜#14）

### #7 MSYS の C ロケールの `[[:space:]]`

- MSYS の bash で `LC_ALL=C` の時、`[[:space:]]` がバイト 0xA0 を含む。UTF-8 の「ム」（E3 83 A0）の三バイト目を空白と読み、名前「セラフィム」が途中で切れた。Linux の C ロケールでは起きない。
- svar は空白を空白とタブの二つだけと書く。見張る柵: `name_with_A0_byte`

### #11 Windows PowerShell 5.1 のパイプ

- パイプでネイティブの標準入力へ書く時、`$OutputEncoding`（既定は us-ascii）で ASCII の外の字を `?` に変える。`?` は bash ではグロブなので、別の名前に化けることがある（`echo かな` → `echo ??` → 二字の名前のファイル `VS` に当たった）。svar は `ok` と言った。
- `-s` に `--len` と `--sha256` を付ければ終了 4 になる。付けない時は見張っていない。

### #12 CRLF を Linux へ

- Python の `text=True` などのテキストモードの親は、標準入力の行末を CRLF にする。Git Bash（MSYS の bash 5.3.15）は CR を黙って捨てるので、そのまま走る。
- ところが `--wsl` で Linux の bash へ渡すと CR が残り、`cd /tmp` が `$'/tmp\r'` になって失敗した。最後の行が通れば終了 0 なので、svar は `ok` と言った。
- `--len` と `--sha256` を付ければ終了 4（送った 28 バイトに対して 31 バイト）。付けない時は見張っていない。

### #13 Git Bash の読みが、後ろの `$(…)` の CR で落ちる

- 二重引用の中で、前にもう一つ `$(…)` があり、その後ろの `$(…)` に CR を作る ANSI-C の書き方（`$'\r'` か `$'\x0d'`）があると、走る前の読みで ``unexpected EOF while looking for matching `)'`` になる。
- 再現の台本は `repro/cr_in_comsub.sh`。

| 台本（一行） | Git Bash 5.3.15 | WSL bash 5.3.9 |
|---|---|---|
| `echo "a $(echo "b") $(echo $'\r')"` | 落ちる | 無事 |
| `echo "a $(echo b) $(echo $'\r')"`（前の `$(…)` に引用なし） | 落ちる | 無事 |
| `echo "a $(echo "b") $(echo $'\x0d')"` | 落ちる | 無事 |
| `x="a $(echo "b") $(echo $'\r')"`（代入の中） | 落ちる | 無事 |
| `echo "$(echo $'\r') $(echo "b")"`（CR の `$(…)` が先頭） | 無事 | 無事 |
| `echo "$(echo $'\r')"`（一つだけ） | 無事 | 無事 |
| `echo "a $(echo "b") $(printf '\r')"`（走らせてから CR を作る） | 無事 | 無事 |
| `echo "a $(echo "b") $(echo $'\t')"` | 無事 | 無事 |

- 上流の bash 5.3 の直し（10〜15 番）は、どれも構文の読み（`parse.y`）に触れていない（GNU の当て物の説明で確かめた。触れているのは `jobs.c`・`mapfile.def`・`execute_cmd.c`・`sig.c`・`read.def`）。
- 原因の見込みは、MSYS2 が bash に当てている `0005-bash-4.3-msys2-fix-lineendings.patch` の、字を読む所（`shell_getc`）の CR を読み捨てる一行（`if (c == '\r') continue;`）。**当て物を外した bash を組んで確かめてはいない（未確認）**。
- 見つけたきっかけは anthropics/claude-code#112905 の 2026-12-10 のコメント。そこには `$'\t'` でも起きると書かれているが、測った機体では起きなかった（食い違い）。
- svar では塞げない（bash 本体の読みだから）。終了 0 でなく大きな声で落ちるので、svar は `err` と言う。避け方: CR は `$(printf '\r')` で作る。

### #14 `$(…)` が末尾の CR LF の CR も外す

| 台本 | Git Bash 5.3.15 | WSL bash 5.3.9 |
|---|---|---|
| `z=$(printf 'a\r\n'); printf '%s' "$z"` | `a` | `a\r` |
| `y=$(printf 'a\r'); printf '%s' "$y"` | `a\r` | `a\r` |

- LF の付かない CR は残る。不具合か、Windows の CRLF に合わせた意図された作りかは確かめていない。
- svar の `{名.out}` は、Windows と Linux で一致しないことがある（見張っていない）。
- 測る時の注意: 出力を `$(…)` で受け取ると、受け取る側でこの形が起きて、中で消えたのか外で消えたのかが分からなくなる。出力はファイルに書いてから `od` で見る。

## 4.5 MSYS の bash の中の CR・配列・道（#15〜#18）

2026-12-12 に、Git Bash 5.3.15・MSYS2 の bash 5.3.20-3・WSL の bash 5.3.9 で測った。どれも `repro/` の台本がバイトを出す。

### #15 宣言の組み込み越しの配列の代入が CR を落とす

| 書き方 | Git Bash 5.3.15 / MSYS2 5.3.20-3 | WSL bash 5.3.9 |
|---|---|---|
| `local a=("$@")`・`local -a b=("$1")`・`declare -a c=("$1")`・`local -A h=([k]="$1")`・`readonly -a r=("$v")` | `a CR LF b` → `a LF b`、`a CR b` → `ab` | 残る |
| `local d; d=("$@")`・`e+=("$1")`・`local s="$1"`（スカラ） | 残る | 残る |

- 黙って落ちる。svar 自身が引数を `local all=("$@")` で写していたので、行末が CRLF の命令から CR が消え、「直した」の印（`normalized`）が一度も出ていなかった。
- svar は引数を配列へ写さず、その場で読む形にした。見張る柵: `c_crlf_normalized`、壊し方 `arr_copy`。
- 利用者の bash の台本の中で起きる分は塞げない。避け方: 宣言と代入を分ける（`local a; a=("$@")`）。
- 再現: `repro/cr_in_array_decl.sh`

### #16 `$(…)` の中に書いた `$'\r'` が落ちる

| 書き方 | Git Bash 5.3.15 / MSYS2 5.3.20-3 | WSL bash 5.3.9 |
|---|---|---|
| `x=$(printf '%s' $'a\r\nb' \| od -c)` | `a \n b`（CR が無い） | `a \r \n b` |
| 同じ中身をバッククォートで囲む | `a \r \n b` | `a \r \n b` |
| `v=$'a\r\nb'; x=$(printf '%s' "$v" \| od -c)`（外で作った変数） | `a \r \n b` | `a \r \n b` |
| `x=$(printf '%s' "a$(printf '\r')b" \| od -c)`（`printf` で作る） | `a \r b` | `a \r b` |

- #13 は大きな声で落ちるが、こちらは黙って CR だけが消える。同じ根（`$(…)` の中身を文字に戻して読み直す時に、MSYS2 の当て物の入った読み口が CR を飛ばす）という見立てで、当て物を外した bash は組んでいないので未確認。
- こちらの柵の一本（`c_crlf_normalized`）がこの形で書かれていて、落ちるまで何も確かめていなかった。柵の中で CR を作る時は、`$(…)` の外で変数に入れる。
- 再現: `repro/cr_ansi_in_comsub.sh`

### #17 角括弧のあるフォルダで起こした PowerShell 5.1

- 今の場所が `…\[set]` の時、Windows PowerShell 5.1.26100.9818 の `Get-Location` は `C:\WINDOWS\System32\WindowsPowerShell\v1.0`、`[Environment]::CurrentDirectory` は元の場所だった。相対の道が、コマンドレットと .NET で別の場所を指す。
- `Set-Location -LiteralPath ([Environment]::CurrentDirectory)` を先に打つと、元の場所に戻った（相対の道で書いたファイルが元の場所にできた）。
- PowerShell 7.7.1 は、どちらも元の場所だった（別の測り）。
- svar からは塞げない（PowerShell の起動の中）。再現: `repro/ps51_bracket_cwd.sh`

### #18 `LC_ALL=C` の `cygpath`

- `LC_ALL=C cygpath -m '/tmp/…/sp ace 日本'` は `…/sp ace ` までを出して終了 0。`LC_ALL=C.UTF-8` なら全部出る。
- svar は字を読むために `LC_ALL=C` にしているので、`TMPDIR` に日本語がある時に `wsl(…)` が命令のファイルの道を失っていた（WSL の bash が「No such file」で終了 127）。道を変える時だけ UTF-8 のロケールで `cygpath` を呼ぶ形にした。
- 見張る柵: `wsl_spaced_tmp_and_args`、壊し方 `wpath_c`。再現: `repro/cygpath_c_locale.sh`

### 0.8.0 で変わった扱い（#5・#12・#14）

- #5: `wsl(…)` は `wsl.exe -e bash ファイル 引数…` で起こす。空白と日本語の道も、引数の一本ずつも、そのまま届いた（柵 `wsl_spaced_tmp_and_args`）。道の字の制限（`A-Za-z0-9/._~-` の外は終了 126）は外した。
- #12: 記術の読み込みと一行の口は、CR LF を LF に直す（単独の CR は残す）。一行の口は、直した時に声へ `"normalized":"crlf"` を出す。
- #14: `{名.out}` と声の `out` は、末尾の CR と LF を svar が自分で外す（どの機体でも同じ）。一字も変えずに渡す時は `{名.path}`。
- #13・#14 は、MSYS2 の最新（bash 5.3.20-3・runtime 3.6.12-1）でも同じに起きた。

## 4.6 svar から起こすネイティブの道具（#19・#20）

- **#19 ネイティブの道具への `/dev/null`。** svar は子へ `MSYS_NO_PATHCONV=1` を渡すので、`/` で始まる引数は書き換わらずに Windows の道具へ届く。`/dev/null` も同じで、2026-12-13 に svar の中で `curl -s -o /dev/null -w '%{http_code}' URL` が `200` と出したうえで終了 23 になった（svar の外では 0）。ネイティブの道具を走らせる行では `nul` か、作業の置き場のファイルを書く。
- **#20 ネイティブの道具へ渡す ASCII の外の字。** 同じ日に、Git Bash から `curl -d '{"body":"二行目"}'` で送った本文が、手元の口に別のバイトで残った。同じ本文を `--data-binary @ファイル`（UTF-8）で送ると、そのまま届いた。どこの変換で変わったかは確かめていない。

## 5. svar から塞げない形（#10）

- 親のシェルが組み立てた引数（`bash -c "svar … -c '…'"` のように、シェルの文字の中で svar を呼ぶ）は、その文字が境目で変わっていても svar からは見分けられない。svar の `$PPID` は親のシェルの番号になり、ネイティブの親と見分けられないから（`exec` で置き換わる一つの単純な命令だけは `$PPID` が 1 のまま）。
- 避け方: svar を境目の向こうから直に呼ぶ（`bash svar --argv-sha256 …`）か、`-s` か記術のファイルで渡す。

## 6. Windows の不具合ではない番号（#6・#8）

- #6: svar 0.4.0 は `export LC_ALL=C` を `sh(…)`・`wsl(…)` の子まで漏らしていた。#1 の上限はロケールで動くので、svar 越しに起こした MSYS の子は上限が 8,191 になっていた。0.4.1 で、子へは呼んだ人のロケールを返すように直した（柵 `child_lc_unset` `child_lc_kept`）。
- #8: `pytest … | tail` のように、パイプの後ろの終了 0 で失敗が隠れる。どの bash でも起きる。svar は `@expect` / `@reject` で出力を見る（柵 `expect_mismatch_err` `c_expect`）。

## 7. 避け方（まとめ）

穴は「向き」に開いている（`repro/` と柵で測った）。

| 向き | 9,000 字 | 40,000 字 | `* ? [..] {a,b} ~` | 改行 | 引用符 |
|---|---|---|---|---|---|
| Windows のネイティブ → MSYS | 黙って 8,186 字で切れる | 同じ | 展開される | 割れる | 化ける |
| MSYS の bash → MSYS の bash | 無事 | 無事 | 無事 | 無事 | 無事 |
| MSYS の bash → `wsl.exe`（引数で渡す） | 無事 | `Argument list too long`（大きな声） | 無事 | 割れる | 無事 |
| svar の `sh` / `wsl`（ファイルで渡す） | 無事 | 無事 | 無事 | 無事 | 無事 |

- ネイティブのプロセスから MSYS の exe を起こす時は、空白も引用符もグロブの字も改行も無い短い引数（道）だけを渡す。中身はファイルか標準入力で渡す。
- MSYS の bash の中から起こす分は崩れない（Cygwin のプロセスどうしは、引数の並びを Windows のコマンドラインを通さずに渡す）。だから、解釈器そのものを bash で書けば、いちばん危ない向きを一度も通らない。
- どうしても引数で渡す時は、端から端まで照らす（svar の `--argv-sha256`・`--len`・`--sha256`）。
- PowerShell 5.1 のパイプで ASCII の外の字を渡さない。行末は LF にする。

## 8. Claude Code の Bash の道具

Claude Code の Bash の道具は、Windows ではネイティブのプロセスから Git Bash を起こすので、同じ穴を踏んでいた（下の外の報告）。公式の変更履歴（CHANGELOG.md）:

| 版 | 書いてあること（原文） |
|---|---|
| 2.1.335 | Windows: Fixed long Bash commands reaching Git Bash cut short: they now arrive whole, or are refused with a message (on Pro and Max plans) |
| 2.1.336 | Windows: Changed 2.1.335's long-command, path-hint and working-folder Bash fixes to also apply on Team, Enterprise and API keys; `disableWindowsBashCommandSplit` turns off the command split |
| 2.1.337 | Windows: Fixed long Bash commands being cut short in Git Bash, … on Bedrock, Vertex, Foundry, gateway sign-ins, and with telemetry off |
| 2.1.340 | Windows: Changed how Bash commands treat backslashes, to match Git Bash; check skills and instructions for commands with two backslashes in a row |
| 2.1.341 | Windows: Changed Bash to refuse most commands whose backslashes a `PreToolUse` hook doubled. Remove such a hook: since 2.1.340 it isn't needed, and it can make `rm` delete the wrong files |

2.1.337 で測った物:

- 長さ: 10,000 字あまりの命令が、末尾の `echo SVAR_END` まで走った。bash に届いた `-c` は 1,581 字で、命令は分けて渡されていた。
- バックスラッシュ: `printf '%s\n' 'a\\b'` は `a\b` になった（短い命令はまだ半分になる）。

MSYS のランタイムの側は直っていない。Claude Code は自分の側で運び方を変えて避けたが、ネイティブの親から Git Bash を起こす道（Python・Node・PowerShell の台本や、ほかのハーネス）は、今も穴が開いている。

## 9. 外の報告（2026-12-12 の状態）

| 報告 | 中身 | 状態 |
|---|---|---|
| [git-for-windows/git#6516](https://github.com/git-for-windows/git/issues/6516) | 長さ（8,186 字） | open |
| [git-for-windows/git#6517](https://github.com/git-for-windows/git/issues/6517) | 引用の中のバックスラッシュの半分・`MSYS=noglob` | open |
| [msys2/msys2-runtime#404](https://github.com/msys2/msys2-runtime/issues/404) | 長さ（8,186 字） | open |
| [anthropics/claude-code#85111](https://github.com/anthropics/claude-code/issues/85111) | Bash の道具の切れ | open |
| [anthropics/claude-code#97692](https://github.com/anthropics/claude-code/issues/97692) | Bash の道具の切れ | open |
| [anthropics/claude-code#102533](https://github.com/anthropics/claude-code/issues/102533) | 切れとバックスラッシュ | open |
| [anthropics/claude-code#112905](https://github.com/anthropics/claude-code/issues/112905) | 8 KB を超える命令の切れ | open |
| [anthropics/claude-code#92543](https://github.com/anthropics/claude-code/issues/92543) | 切れとバックスラッシュ | closed（2026-11-20、#102533 と重複） |
| [NousResearch/hermes-agent#156436](https://github.com/NousResearch/hermes-agent/issues/156436) | 包みが長さの上限を超える | closed（2026-11-30） |
| [rtk-ai/rtk#4326](https://github.com/rtk-ai/rtk/issues/4326) | 引用の中のバックスラッシュ | open |

git-for-windows/git#6516 には、Git for Windows のメンバーが「Cygwin のチームは少なくとも 2014 年から知っている」と書き、Cygwin のメーリングリストを引いている（2026-10-26 のコメント）。なぜ直されていないかは確かめていない。

## 10. 再現の台本

| 台本 | すること |
|---|---|
| `repro/cr_in_comsub.sh` | #13・#14。同じ台本を Git Bash と Linux の bash で走らせて比べる |
| `repro/cr_in_array_decl.sh` | #15。配列の代入の書き方ごとに、要素のバイトを出す |
| `repro/cr_ansi_in_comsub.sh` | #16。`$'\r'` を書く場所ごとに、届いたバイトを出す |
| `repro/ps51_bracket_cwd.sh` | #17。角括弧のフォルダで PowerShell 5.1 を起こし、二つの「今の場所」を出す |
| `repro/cygpath_c_locale.sh` | #18。ロケールごとの `cygpath` の出力を比べる |
| `repro/split4.py` | 同じ引数を五つの道（Windows→MSYS・svar・MSYS→MSYS・Linux→Linux・Windows→WSL）で通し、届いた中身を比べる |
| `repro/received.py` | `bash -c` に n 字を渡した時、bash が受け取った長さ（`BASH_EXECUTION_STRING`）を測る |
| `repro/edge_bisect.py` | 崩れる境目の字数を二分探索する |
| `repro/quoted.py` | 一本の引数の中の字の種類で、受け取りが変わるかを見る |
| `repro/split.py` | 改行が区切りになるか・上限が引数ごとか |
| `repro/inside.sh` | MSYS の bash の中から起こす時は崩れないことを見る |
| `tests/native/` | 本物の境目の柵（親ごとの台本と、受け取った引数を見せる `probe.sh`） |

## 11. 確かめていないこと

- #13 の原因（MSYS2 の当て物を外した bash を組んでいない）。外の報告の `$'\t'` との食い違い。
- 2.1.341 でもまだ切れるという外の報告（#112905）の条件。
- PowerShell 7（`pwsh`）と `cmd.exe` を親にした時の包み方。
- 親の見分けで、`timeout.exe` 以外の道具を挟んだ時と、二つ以上挟んだ時。
- MSYS2 ではない素の Cygwin。
- 子のロケールが UTF-8 でない時の指紋（届いたバイトが違うので終了 4 に倒れる見込み）。

## 12. 出どころ

- msys2-runtime の tag `msys2-3.6.9`: `winsup/cygwin/dcrt0.cc`（`build_argv`・`globify`・`insert_file`・`initial_setlocale`）、`winsup/cygwin/glob.cc`（`patbuf[MAXPATHLEN]`・`GLOB_NOCHECK`・`GLOB_BRACE`・`GLOB_QUOTE`）、`winsup/cygwin/winsup.h`（`issep`）、`winsup/cygwin/local_includes/wchar.h` の 56〜62 行（`mbrtowi` → `mbrtoc32`）
- MSYS2-packages の `bash/0005-bash-4.3-msys2-fix-lineendings.patch`
- GNU bash 5.3 の公式の当て物 `bash53-010`〜`bash53-015`
- Claude Code の CHANGELOG.md（anthropics/claude-code）
- 9 章の GitHub の報告

## svar 0.8.0での現在の扱い

上の過去の観測と、現在の実装は区別します。#5はwsl.exe -eによるファイル起動、#12はCRLFだけの正規化、#14は文字列の末尾CR/LFを両OSで同じように除く形です。正確な出力バイトは{name.path}に残ります。#15は宣言と配列代入の分離、#18はパス変換だけUTF-8ロケールを使う形で解釈器自身の不具合を塞ぎました。#13・#16など利用者のBash内部で起きる挙動は修正していません。仕様と制約は ../README.ja.md、今の検査結果は ../docs/VALIDATION.md を参照してください。
