#!/usr/bin/env bash
# 柵が本当に効くかを見る。bin/svar を一か所ずつ壊した写しを作り、tests/test.sh が赤になるかを数える。
# 置き換えが当たらなかった写しは「壊せなかった」と出し、緑にも赤にも数えない（最後に終了 1）。
#   bash tests/mutate.sh            # 全部
#   SVAR_MUT="no_pure no_in" bash tests/mutate.sh   # 選んだ物だけ
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
M=$(mktemp -d "${TMPDIR:-/tmp}/svarmut.XXXXXX")
declare -A WHY=(
  [fix_ignore_noauto]='the command-line opt-out silently executes repaired scripts'
  [fix_auto_clean]='clean scripts emit empty repair records'
  [fix_auto_plan]='auto unexpectedly emits wave plans'
  [fix_ignore_env]='implicit repair runs without SVAR_AUTO=1 (Auto became the default again)'
  [fix_default_off]='SVAR_AUTO=1 no longer turns implicit repair on'
  [fix_default_on]='Auto is the default again (0.21 behaviour)'
  [fix_runs_preview]='preview executes the corrected program'
  [fix_auto_guard]='automatic execution adopts a review-only success guard'
  [fix_reports_no_rule]='corrections are omitted from the repair report'
  [term_leaves_lines]='止められた時に、走っている行を止めない（0.18.1 の前へ戻す）'
  [read_unbounded]='read readiness check ignores deadline'
  [one_shot_original]='read a one-shot script twice'
  [pure_reuse]='reuse a plain script without its identity'
  [timeout_no_kill]='readiness check ignores TERM and survives'
  [notice_loud]='時間切れの子を包まず、bash の「Killed」の知らせを svar の中身ごと標準エラーへ出す（0.23.4 の前へ戻す）'
  [no_parallel]='run independent steps serially'
  [wsl_argv]='wsl へ中身を引数で渡す（境目の穴へ戻す。WSL の柵が走らない機体では緑が正しい）'
  [sh_argv]='sh へ中身を bash -c の引数で渡す（境目は通らないが、@strict の前置きはファイルにしか書かないので赤になる）'
  [no_expect]='@expect を見ない'
  [no_verify]='@verify で読み戻せなかった行を ok にする'
  [no_guard]='?. を見ない'
  [space_class]='空白を [[:space:]] に戻す（MSYS の C ロケールでだけ崩れる。Linux では緑が正しい）'
  [timeout_ok]='時間切れを ok にする'
  [no_len]='--len を照らさない'
  [no_split]='-c の後ろに届いた引数を見ない'
  [no_edge]='照らす手の無い -c の上限ちょうどを見ない（Windows でだけ効く線。Linux では緑が正しい）'
  [no_sha]='--sha256 を照らさない'
  [no_argv_sha]='--argv-sha256 の指紋を照らさない'
  [no_stray]='先頭に無い --argv-sha256 を見ない'
  [no_native]='ネイティブの親を見分けない（Windows でだけ効く線。Linux では緑が正しい）'
  [no_hop]='timeout.exe などを一つ挟んだネイティブの親を見ない（Windows でだけ効く線。Linux では緑が正しい）'
  [block_interp]="<<'END' の塊にも {名.out} を埋める（一字も変えないはずの塊を変える）"
  [block_trim]='塊の行の頭の空白を落とす'
  [no_pipe]='| の受け手の出力を標準入力へ渡さない'
  [no_strict]='@strict を効かせない'
  [no_reason]='許しの印の理由の長さを見ない（rye-fences: 理由の無い許しは、外した柵と同じ）'
  [no_empty]='中身の無い命令に ok と言わせる（rye-fences: 一度も走らない柵）'
  [no_pure]='名乗りの行が無いファイルの中でも svar の文を探す（素の bash の台本を読み替える）'
  [no_open]='ヒアドキュメントや引用の途中かを見ない（bash の字を svar の文として読む）'
  [no_cont]='行末の \ の継続を見ない'
  [no_barrier]='素の bash の塊の後ろの行を、塊を待たせずに走らせる（書いた順を守らない）'
  [no_pad]='塊の前を空の行で埋めない（bash の行番号が元の記術とずれる）'
  [anno_drop]='印だけの行を控えずに素の bash へ流す（0.12.0 までの形）'
  [anno_nonstmt]='印の後に文でない行が来ても止めない'
  [anno_eof]='終わりに残った印だけの行を見ない'
  [anno_known_only]='知っている印の名前だけを印の行と見る（書き間違いが素の bash へ流れる）'
  [anno_line_stmt]='印の読みの誤りを文の行で名指す'
  [anno_any_at]='@ で始まる行を全部印と読む（bash の関数 @notice を奪う）'
  [no_args]='記術の後ろの引数を bash へ渡さない'
  [actor_any]='--as と記術の名乗りが食い違っても通す'
  [no_in]='@in / --in の場所へ入らない'
  [write_corrupt]='write が中身を欠けて書く（読み戻しが気づいて err になる）'
  [write_blind]='write が中身を欠けて書き、読み戻しも見ない'
  [serve_norecheck]='@serve の確かめが通った後に、起こした物が生きているかを見直さない'
  [serve_probe_late]='@serve の確かめを、締切の残り時間で切らない'
  [serve_orphan]='@serve で起こした物が先に終わった時に、残した子を止めない'
  [serve_noguard]='svar が殺された時の見張りを置かない'
  [serve_nokill]='止める時に、TERM を無視する物を KILL しない'
  [serve_died_ok]='@serve で起こした物が終わりまでに自分で終わっていても、止めたと言う'
  [pure_copy]='名乗りの行が無いファイルを、元の道ではなく写しで走らせる（$0 と BASH_SOURCE が変わる）'
  [pure_rel]='--in がある時に、元の道を絶対の道にしない'
  [wpath_c]='cygpath を C のロケールのまま呼ぶ（Windows でだけ、日本語の道が落ちる。Linux では緑が正しい）'
  [after_ignored]='@after(…) の行を、書いた行の終わりを待たずに始める（0.18.0）'
  [after_stale_all]='@after(…) の行でも、--again で書いた順の上の行全部を見る（0.18.0）'
  [undo_as_rescue]='@undo の拾い直しを、ふつうの拾い直しと同じに ok で終える（0.18.0）'
  [undo_any_line]='拾い直しでない行の @undo を断らない（0.18.0）'
  [tx_up_commit]='展開の子が、親の組の控えを自分で書いてしまう（0.18.0）'
  [tx_up_drop]='展開の子が渡した控えを、親が書かない（0.18.0）'
  [said_off]='summary.said を出さない（0.18.0）'
  [native_noconv]='svar_native が MSYS の道の変換を入れない（Windows でだけ効く線。Linux では緑が正しい）'
  [lang_flag_ignored]='--lang を読み捨てる（0.18.0）'
  [hold_ignored]='@hold を見ずに、同じ名を握る行を同時に走らせる'
  [hold_take_none]='@hold の名を握ったと控えない'
  [hold_alone_ignored]='@hold(*) を、ほかの行が走っている間にも起こす'
  [hold_alone_late]='@hold(*) を待つ間に、後ろの行を先に起こす（一本だけで走る番を奪われる）'
  [hold_name_unset]='握った名を unset "HELD[$h]" で放す（$ を含む名が変数として開かれて落ちる・0.18.1 の前へ戻す）'
  [hold_alone_overtaken]='@hold(*) の行が起こせない間に、後ろに書いた行を先に起こす（0.18.1 の前へ戻す）'
  [hold_alone_need_none]='@hold(*) の行が待つ後ろの行まで止める（組の後ろの行が起きず、待ちが終わらない）'
  [wait_cycle_off]='待ちの輪を断らずに走らせる（0.18.1 の前へ戻す）'
  [block_graph_last]='図で、塊が待つ相手を一つ前の行だけにする（0.18.1 の前へ戻す）'
  [block_plan_none]='計画で、塊が待つ相手を出さない（0.18.1 の前へ戻す）'
  [barrier_plan_hidden]='計画で、塊の後ろの行が塊を待つことを出さない'
  [child_hold_unlifted]='中身の決まった子の握る名を、子を呼ぶ行に握らせない（0.18.1 の前へ戻す）'
  [rescue_unknown_ok]='送ったまで（unknown）の受け手も拾い直す（二度やることになる）'
  [rescue_counts_failed]='拾い直した行も、通らなかった行として数える'
  [rescue_always]='受け手が通っていても、拾い直しの行を走らせる'
  [rescue_reads_out]='!| が受け手の標準エラーではなく標準出力を渡す'
  [tx_no_stage]='@tx の write を、組を待たずにその場で書く'
  [tx_commit_on_fail]='組に ok でない行があっても書く'
  [tx_no_wait]='組の外の行が、組の決まる前に読む'
  [tx_emit_early]='組の決まる前に、組の行の声を出す'
  [tx_rollback_keep_out]='書かなかった write の出力に、書く先の道を残す'
  [tx_serve_ok]='@serve の行に @tx を許す'
  [tx_expect_skip]='@tx の write の @expect・@reject を見ない（0.15.0）'
  [tx_commit_unheld]='@tx の確定を、同じ資源を握る行が走っている間にも行う（0.15.0）'
  [resv_ignored]='確定を待つ組が控えた資源を、ほかの行に握らせる（0.15.0）'
  [piped_as_done]='| の後ろに終了コードが隠れる行を「できたと言える」に混ぜる（0.15.0）'
  [pipe_left_off]='最後の | の左が落ちても ok と言う（0.16.0）'
  [pipe_left_sigpipe]='SIGPIPE（141）も左が通らなかったと数える（0.16.0）'
  [pipe_left_env_leak]='罠の書き先と BASH_ENV を子へ漏らす（0.16.0）'
  [pipe_left_user_env]='呼んだ人の BASH_ENV を読まない（0.16.0）'
  [pipe_left_shape_newline]='行の末の | cat を形の警告で見落とす（0.15.0 の穴に戻す）'
  [pipe_left_observed_any]='罠で読めなかった | まで「見た」と数える（0.16.0）'
  [staged_any]='@tx の write でない行にも {名.staged} を許す'
  [graph_no_op]='--graph が拾い直しの辺を . と描く'
  [expand_rescued_lost]='展開の子で拾い直した数を、親へ渡さない'
  [path_raw]='{名.path} を読む側から開ける形にしない（Windows の py でだけ崩れる。Linux では緑が正しい）'
  [again_all]='--again で、前に ok だった行も走らせ直す'
  [again_resend]='--again で、送ったまで（unknown）の行を @idem 無しで送り直す'
  [again_chunk]='--again で、前の行が走り直しても、素の bash の塊を使い回す'
  [again_write]='--again で、書く先の中身が変わっていても書き直さない'
  [each_noenv]='|* で SVAR_ITEM を渡さない'
  [each_zero_ok]='|* の項目が 0 個でも ok と言う'
  [each_nocap]='|* の上限を見ない'
  [no_crlf]='一行の口が行末の CRLF を直さない'
  [cr_all]='記術の読み込みで、単独の CR まで消す'
  [clip_head]='長い出力の尻を落とす'
  [clip_units]='長さを bash の ${#v} で数える（Windows でだけ、絵文字を 2 と数える。Linux では緑が正しい）'
  [utf8_raw]='UTF-8 として読めないバイトを、そのまま声の JSON へ出す'
  [serve_nostop]='@serve で起こした物を、終わりに止めない'
  [serve_blind]='@serve の確かめを見ずに「起きた」と言う'
  [again_tpl]='--again が .again の回数の変更を見落とす'
  [arr_copy]='引数を local a=("$@") で写す（Git Bash でだけ、要素の中の CR が落ちる。台帳 #15。Linux では緑が正しい）'
  [no_link]='書く先がリンクでも、リンクごと置き換える（リンクを作れる機体でだけ赤になる。Windows では緑が正しい）'
  [missing_translation_fallback]='英訳が無い鍵を、日本語に黙って戻す'
  [wave_wall]='前の波が全部終わるまで、次の波の行を始めない（関係の無い行を待つ）'
  [no_deps]='待つ相手が終わる前に行を始める'
  [chunk_early]='bash の塊を、上の行が終わる前に始める'
  [after_chunk_early]='塊の後ろの行を、塊が終わる前に始める'
  [brief_all]='軽い返りで、ok でない行まで短くする'
  [brief_hide_out]='軽い返りで、読まれていない行の出力まで隠す'
  [brief_hide_failed]='軽い返りで、渡した先が落ちても出力を隠す'
  [brief_order_counts]='軽い返りで、順番だけの . を出力を読んだと数える'
  [brief_state_counts]='軽い返りで、{名.state} だけの行も出力を読んだと数える'
  [brief_emit_early]='軽い返りで、読む行が終わる前に声を出す（読んだ行の成否を見ずに決める）'
  [brief_keep_allow]='軽い返りの ok でない行に allow を残す'
  [brief_full_not_ok]='軽い返りの ok でない行を既定のまま出す（六つの欄を外さない）'
  [brief_no_actor]='軽い返りの返事から名乗りを外す'
  [brief_items_full]='軽い返りで、全部 ok の項目の内訳まで出す'
  [brief_wrote_full]='軽い返りで、書いた指紋まで出す'
  [brief_cwd_always]='軽い返りで、走りの場所と同じ場所も出す'
  [brief_no_work]='軽い返りで、置き場の道を返さない'
  [brief_no_full]='軽い返りで、切った出力の全文の道を返さない'
  [literal_off]='bash の塊の {名.欄} を知らせない'
  [literal_any_name]='上で付いていない名前の {名.欄} まで知らせる'
  [again_upstream]='--again で、上の外へ効きうる行が走り直しても、名前で読んでいない下の行の古い ok を使い回す'
  [again_upstream_wait]='--again で、上の外へ効きうる行が終わる前に、下の行の使い回しを決める（読むだけの行が古い中身を読む）'
  [again_upstream_skip]='--again で、今回飛ばした上の行まで走り直したと数える'
  [again_stale_rc]='--again で、前の結果のまま unknown にした行があっても終了 0 にする'
  [reply_noisy]='終了 0 で標準エラーに出力があり、成功の条件の無い行も「できたと言える」に入れる'
  [serve_probe_silent]='@serve が起きなかった時、確かめの最後の結果を err に載せない'
  [again_upstream_write]='--again で、中身が変わらず書き直さなかった write まで走り直したと数える'
  [reply_stale_cause]='前の結果のままの行の返事に、どの行が走り直したせいかを添えない'
  [expand_no_ns]='展開した子の行の名前に「行の名/」を付けない'
  [expand_no_voices]='展開した子の行の声を出さない'
  [expand_no_merge]='展開した子の行を、親の返事に入れない'
  [expand_no_check]='中身の決まった svar の記術を、走らせる前に読まない'
  [expand_check_lang]='走らせる前の読みの訳を、呼んだ人の言葉で出さない'
  [expand_no_records]='子の記録が無い時（断られた・殺された）の訳を見ない'
  [expand_trust_exit]='子の記録の通らなかった数を見ずに、終了コードだけで決める'
  [expand_unknown_ok]='子の確かめられていない行を、親で通らなかったと言い換える'
  [expand_empty_ok]='展開する物が無いのに ok と言う'
  [expand_no_depth]='svar の入れ子の深さの上限を見ない'
  [expand_no_max]='svar の記術の行の上限を見ない'
  [expand_retry_fresh]='やり直しで、前の試しの ok だった子の行も走らせ直す'
  [expand_resume_fresh]='--again で、前の展開を子へ渡さない（ok だった子の行も走らせ直す）'
  [expand_no_stale]='--again で、上の行が走り直したことを子へ伝えない'
  [expand_child_stale_off]='子が、親から伝えられた走り直しを見ない'
  [expand_timeout_err]='時間切れの展開を unknown でなく err にする'
  [expand_as_bash]='svar の呼び出しの記術を、名乗りが無いからと素の bash で走らせる'
  [expand_no_reply_out]='子の返事の文を、その行の出力（{名.out}）にしない'
  [locale_lost]='子へ呼んだ人のロケールを返さない'
  [hello_no_tty]='Hello, world を、端末が無くても（プログラムからでも）受ける'
  [hello_no_sudo]='Hello, world で sudo のパスワードを確かめない（sudo の柵が走る Linux でだけ赤になる。Windows では緑が正しい）'
  [hello_child_ok]='行が書いた記術にも Hello, world を名乗らせる'
  [hello_reason_always]='Hello, world が無くても、許しの理由を求めない'
  [hello_again_always]='Hello, world が無くても、.again に @idem を求めない'
  [hello_plan_flag]='計画に、人間が名乗ったことを出さない'
  [hello_up_no_check]='名乗りの後の Hello, world では、端末も sudo のパスワードも確かめない'
  [hello_up_retro]='Hello, world より前の行まで人間権限にする'
  [hello_up_twice]='Hello, world を二度言わせる'
  [hello_up_child_ok]='受け継いでいない子にも、名乗りの後の Hello, world を言わせる'
  [hello_up_heredoc]='bash の塊の途中（ヒアドキュメント）の Hello, world まで昇格と読む'
  [actor_late_ok]='Hello, world の後ろの As 名前, plz. を断らない'
  [sub_human_alone]='--sub-human を、svar の呼び出しの外（--sub なし）でも受ける'
  [sub_human_all_lines]='Hello, world より前の行の子にも人間権限を渡す（端末のある root の柵でだけ赤になる）'
  [hello_up_rename]='名乗りの後で上がっても、名前を sudo が確かめた人に替える（端末のある root の柵でだけ赤になる）'
  [hello_up_no_record]='返事に、sudo が確かめた人と人間権限の始まりを出さない（端末のある root の柵でだけ赤になる）'
  [esc_reject_unknown]='何も逃がさない \ を今までどおり断る（記術ごと走らない）'
  [esc_drop_backslash]='何も逃がさない \ を落とす（命令へ \| ではなく | が届く）'
  [esc_form_feed]='\f を改ページに変える（C:\fio の道が黙って変わる）'
  [esc_slash]='\/ を / に変える（sed の \/ が黙って変わる）'
  [esc_u_strict]='後ろに十六進四桁の無い \u を断る（C:\users で記術ごと走らない）'
  [esc_no_newline]='\n を改行にしない'
  [read_pipe_twice]='<( ) の管を一時ファイルに受けずに二度読む（NUL を数えた後の本文が空になる）'
  [nul_ignored]='記術の NUL を数えない（黙って消えて前後の字がつながる）'
  [fix_pipe_off]='最後の | の左を命令の決まりで判じない（0.21 の unknown のまま）'
  [pipe_known_auto_only]='Auto の時だけ命令の決まりで判じる（同じ走りの状態が旗で変わる）'
  [pipe_known_shadow]='走り終えた時に関数か別名だった名でも、命令の決まりで判じる（grep という名の関数を grep と読む）'
  [pipe_trap_names]='罠が走り終えた時の関数と別名を残さない'
  [fix_pipe_answers]='grep の 0 件（終了 1）を通らなかったと数える'
  [fix_pipe_partial]='ls・find の 0 以外を通らなかったと言い切る（読めた分は本物なのに）'
  [fix_pipe_closes]='head が先に閉じた左の終了を通らなかったと言い切る'
  [fix_pipe_guess]='引用の中の | があっても、命令の名を当て推量する'
  [fix_pipe_dyn]='$x のように走るまで決まらない名を、名として読む'
  [fix_pipe_bp]='Broken pipe（右が先に閉じた）を通らなかったと言い切る'
  [fix_pipe_ok_note]='grep の 0 件を ok にした訳を書かない'
)
swap() { # swap ファイル 元の字 新しい字 — 正規表現を使わずに、最初の一か所を置き換える。当たらなければ 1
  local s; s=$(cat "$1"; printf x); s=${s%x}
  [[ $s == *"$2"* ]] || return 1
  printf '%s' "${s/"$2"/"$3"}" >"$1"
}
swap_all() { # 当たる所を全部
  local s; s=$(cat "$1"; printf x); s=${s%x}
  [[ $s == *"$2"* ]] || return 1
  printf '%s' "${s//"$2"/"$3"}" >"$1"
}
mut() { # mut 名 — 壊した写しを $M/名 に作る
  local f=$M/$1; cp "$HERE/bin/svar" "$f"
  case $1 in
    fix_default_off) swap "$f" 'then FIX_MODE=auto; fi' 'then FIX_MODE=; fi' ;;
    fix_ignore_env) swap "$f" ' && ${SVAR_AUTO:-0} != 0' '' ;;
    fix_default_on) swap "$f" '${SVAR_AUTO:-0} != 0' '${SVAR_AUTO:-1} != 0' ;;
    fix_auto_plan) swap "$f" '[[ -n $FIX_EDITS ]] && fix_report run' 'if [[ -n $FIX_EDITS ]]; then fix_report run; do_plan; fi' ;;
    fix_auto_clean) swap "$f" '[[ -n $FIX_EDITS ]] && fix_report run' '[[ $FIX_MODE == auto ]] && fix_report run' ;;
    fix_ignore_noauto) swap "$f" '((!no_auto && !want_plan && !SUBDEPTH))' '((!want_plan && !SUBDEPTH))' ;;
    fix_runs_preview) swap "$f" '[[ $FIX_MODE == fix ]] && exit 0' ':' ;;
    fix_auto_guard) swap "$f" $'if [[ $FIX_MODE == fix ]]; then\n    local r=' $'if [[ -n $FIX_MODE ]]; then\n    local r=' ;;
    fix_reports_no_rule) swap "$f" 'FIX_EDITS+=${FIX_EDITS:+,}' 'local ignored; ignored=' ;;
    wsl_argv) swap "$f" 'runner=(wsl.exe ${SVAR_WSL_DISTRO:+-d "$SVAR_WSL_DISTRO"} -e bash "$lp" "${SARGS[@]}"); shown=$lp' 'runner=(wsl.exe -- bash -c "$arg"); shown=$lp' ;;
    sh_argv) sed -i 's|local runner=(bash "$P.cmd") shown=$P.cmd|local runner=(bash -c "$arg") shown=$P.cmd|' "$f" ;;
    no_expect) sed -i 's|if \[\[ -n ${EXPR\[i\]} \]\] \&\& ! grep|if false \&\& ! grep|' "$f" ;;
    no_verify) sed -i 's|if \[\[ $(<"$P.v.code") == 0 \]\]; then|if true; then|' "$f" ;;
    no_guard) sed -i 's|if ((COND\[i\])) \&\& \[\[|if false \&\& [[|' "$f" ;;
    space_class) sed -i "s|^SP=\$' \\\\t'|SP='[:space:]'|" "$f" ;;
    no_len) swap "$f" '((len == RECV_BYTES)) || refuse' 'true || refuse' ;;
    no_split) swap "$f" '((RECV_EXTRA)) && refuse' 'false && refuse' ;;
    no_edge) swap "$f" '((RECV_BYTES >= 8185)) && refuse' 'false && refuse' ;;
    no_sha) swap "$f" '[[ $got == "$sha" ]] || refuse' 'true || refuse' ;;
    no_argv_sha) swap "$f" '[[ $got == "$want" ]] || refuse' 'true || refuse' ;;
    no_stray) swap_all "$f" '      --argv-sha256) RECV_JSON=' '      --argv-sha256-off) RECV_JSON=' ;;
    no_native) sed -i 's|^native_parent() {$|native_parent() { return 1|' "$f" ;;
    no_hop) sed -i 's|^  \[\[ $pp == 1 \]\]$|  false|' "$f" ;;
    timeout_ok) swap "$f" 'msg rt_timeout; JST=unknown' 'msg rt_timeout; JST=ok' ;;
    block_interp) sed -i 's|skip_ws; read_block "$d"; C_VERB=$q|skip_ws; read_block "$d"; C_VERB=0|' "$f" ;;
    block_trim) sed -i 's|if ((n++)); then body+=$'"'"'\\n'"'"'$l; else body=$l; fi|if ((n++)); then body+=$'"'"'\\n'"'"'$t; else body=$t; fi|' "$f" ;;
    no_pipe) sed -i 's|((PIPE\[i\])) \&\& inp=$W/$r.out|((PIPE[i])) \&\& inp=/dev/null|' "$f" ;;
    no_strict) sed -i 's|if ((strict)); then printf|if false; then printf|' "$f" ;;
    no_reason) swap "$f" '((n >= 10 || HUMAN)) || fail2' 'true || fail2' ;;
    no_empty) sed -i 's|^empty_cmd() {$|empty_cmd() { return 1|' "$f" ;;
    no_pure) swap "$f" '      if ((!SUBDEPTH)); then' '      if false; then' ;;
    no_open) swap "$f" '[[ ! $e =~ $RE_OPEN ]]' 'true' ;;
    no_cont) swap "$f" '((${#t} % 2)) && return 1' ':' ;;
    no_barrier) swap "$f" 'FLOOR=$((w + 1)) LASTBARE=$i' 'LASTBARE=$i' ;;
    no_pad) swap "$f" 'cmd=${pad// /$'"'"'\n'"'"'}$cmd' ':' ;;
    anno_drop) swap "$f" 'if [[ $LINE =~ $RE_ANNO_ONLY ]] && ! is_stmt' 'if false && ! is_stmt' ;;
    anno_nonstmt) swap "$f" 'is_stmt "$LINE" || fail2_msg "$ANNO_LNO"' 'true || fail2_msg "$ANNO_LNO"' ;;
    anno_eof) swap "$f" '[[ -z $ANNO ]] || fail2_msg' 'true || fail2_msg' ;;
    anno_known_only) swap "$f" '|^@[a-z_]+\\([^)]"' '"' ;;
    anno_any_at) swap "$f" 'RE_ANNO_ONLY="^@(idem|pure|strict|in|serve|timeout|expect|reject|verify|hold|tx)(' 'RE_ANNO_ONLY="^@([a-z_]+)(' ;;
    hold_ignored) swap "$f" '      if ! hold_free "$i"; then' '      if false; then' ;;
    hold_take_none) swap "$f" '      hold_take "$i"' '      :' ;;
    hold_alone_ignored) swap "$f" '((running == 0)) || return 1' ':' ;;
    hold_alone_late) swap "$f" "[[ \" \${HOLD[i]} \" == *' * '* ]] && break; continue;" 'continue;' ;;
    rescue_unknown_ok) swap "$f" '      err) ;;' '      err|unknown) ;;' ;;
    rescue_counts_failed) swap "$f" 'if [[ -n ${RESCUER[i]-} ]]; then' 'if false; then' ;;
    rescue_always) swap "$f" $'  if ((RESC[i])); then\n    # 拾い直すのは' $'  if false; then\n    # 拾い直すのは' ;;
    rescue_reads_out) swap "$f" '((PIPE[i] && RESC[i])) && inp=$W/$r.err' ':' ;;
    after_ignored) swap "$f" 'for d in ${AFT[i]-}; do ((DONE[d])) || return 1;' 'for d in ${AFT[i]-}; do :;' ;;
    after_stale_all) swap "$f" 'if ((${AFTSET[$1]-0})); then read -ra ks' 'if ((0)); then read -ra ks' ;;
    undo_as_rescue) swap "$f" 'if [[ -n ${RESCUER[i]-} && -n ${RESUNDO[i]-} ]]; then ((cerr++))' 'if false; then ((cerr++))' ;;
    undo_any_line) swap "$f" '((UNDO[i] && !RESC[i])) && fail2_msg' '((0)) && fail2_msg' ;;
    tx_up_commit) swap "$f" 'TXUP_G=${SVAR_TX_UP-} TXUP_DIR' "TXUP_G='' TXUP_DIR" ;;
    tx_up_drop) swap "$f" '[[ ${KIND[i]} == svar && -s $W/$i.txup/manifest ]] || continue' 'continue' ;;
    said_off) swap "$f" 'sj2="{${sj2%,}}"' "sj2='{}'" ;;
    native_noconv) swap "$f" 'svar_native() { ( unset MSYS_NO_PATHCONV; exec' 'svar_native() { ( exec' ;;
    lang_flag_ignored) swap "$f" '((n++)); SVAR_LANG=${!n}; export SVAR_LANG; ((n++)) ;;' '((n++)); ((n++)) ;;' ;;
    tx_no_stage) swap "$f" '    elif [[ ${KIND[i]} == write && -n ${TX[i]} ]]; then' '    elif false; then' ;;
    tx_commit_on_fail) swap "$f" '[[ $st == ok ]] || { bad=${NAME[i]}; break; }' ':' ;;
    tx_no_wait) swap "$f" '  for d in ${DEPS[i]}; do [[ -z ${TX[d]} || ${TX[d]} == "${TX[i]}" || -n ${TXRES[${TX[d]}]-} ]] || return 1; done' '  :' ;;
    tx_emit_early) swap "$f" ' [[ -z ${TX[i]} || -n ${TXRES[${TX[i]}]-} ]] || break 2;' '' ;;
    tx_rollback_keep_out) swap "$f" '; : >"$W/$i.out"' '' ;;
    tx_serve_ok) swap "$f" '    [[ -n ${TX[i]} ]] && fail2_msg "$LNO" parse_tx_serve' '    :' ;;
    tx_expect_skip) swap "$f" 'if [[ $JST != ok ]]; then rm -f -- "$P.pending" "$P.wrote"; st=$JST reason=$JREASON; fi' ':' ;;
    tx_commit_unheld) swap "$f" '    if [[ -z $bad ]] && tx_holds_busy "$g"; then continue; fi' '    :' ;;
    resv_ignored) swap "$f" '  ((RESV_ALL)) && return 1' '  :' ;;
    piped_as_done) swap "$f" '          elif piped_shape "$i"; then piped+=("$NS${NAME[i]}")' '          elif false; then :' ;;
    pipe_left_off) swap "$f" '    [[ $JST == ok ]] && pipe_left "$i" "$P"' '    :' ;;
    pipe_left_sigpipe) swap "$f" '[[ ${ps[k]} == 0 || ${ps[k]} == 141 ]]' '[[ ${ps[k]} == 0 ]]' ;;
    pipe_left_env_leak) swap "$f" 'unset BASH_ENV SVAR_PIPE_OUT SVAR_USER_BASH_ENV' 'unset SVAR_USER_BASH_ENV' ;;
    pipe_left_user_env) swap "$f" "[[ -n \$__svar_ub ]] && . \"\$__svar_ub\"'" ":'" ;;
    pipe_left_shape_newline) swap "$f" '([[:space:]]|$) ]] || return 1' '([[:blank:]]|$) ]] || return 1' ;;
    pipe_left_observed_any) swap "$f" '((${#np} > 0 && ${#ps[@]} - 2 == ${#np})) && return 1' '((${#np} > 0)) && return 1' ;;
    staged_any) swap "$f" '|| fail2_msg "$LNO" parse_staged_not_tx "${NAME[$1]}"; }' '|| :; }' ;;
    graph_no_op) swap "$f" "((RESC[i])) && { op='!.'; ((PIPE[i])) && op='!|'; }" ':' ;;
    expand_rescued_lost) swap "$f" '"$csk" "$cres" >"$W/.counts"' '"$csk" >"$W/.counts"' ;;
    anno_line_stmt) swap "$f" 'STMT_LNO=$LNO LNO=$ANNO_LNO' 'STMT_LNO=$LNO' ;;
    no_args) swap "$f" '[[ $kind == sh || $kind == wsl ]] && runner+=("${SARGS[@]}")' ':' ;;
    actor_any) swap "$f" '[[ -z $ACTOR || $ACTOR == "${BASH_REMATCH[1]}" ]] || fail2' 'true || fail2' ;;
    no_in) swap_all "$f" '[[ -z $dir ]] || cd -- "$dir" || exit 126' 'true' ;;
    write_corrupt) swap "$f" 'cat <"$inp" >"$tmp" ||' 'head -c 1 <"$inp" >"$tmp" ||' ;;
    write_blind) swap "$f" 'cat <"$inp" >"$tmp" ||' 'head -c 1 <"$inp" >"$tmp" ||' && swap "$f" 'if [[ -z $a || $a != "$b" ]]; then' 'if false; then' ;;
    serve_norecheck) swap "$f" 'if [[ -e $P.code ]]; then' 'if false; then' ;;
    serve_probe_late) swap "$f" '"${NAME[i]}:serve" "$ptmo" /dev/null' '"${NAME[i]}:serve" 10 /dev/null' ;;
    serve_orphan) swap_all "$f" 'EST=err EREASON=$MSG; stop_one "$i"; return' 'EST=err EREASON=$MSG; rm -f "$P.pid"; return' ;;
    serve_noguard) swap "$f" '  guard_service "$pid"' '  :' ;;
    serve_nokill) swap "$f" '  kill -KILL -- "-$pid" 2>/dev/null' '  :' ;;
    serve_died_ok) swap "$f" '[[ -s $W/$i.code ]] && died=' 'false && died=' ;;
    pure_copy) swap "$f" '[[ $kind == sh && -n $PURE_ORIG ]] && runner=' 'false && runner=' ;;
    pure_rel) swap "$f" '&& PURE_ORIG=$PWD/$PURE_ORIG' '&& :' ;;
    wpath_c) swap "$f" 'wpath() { LC_ALL=C.UTF-8 cygpath' 'wpath() { cygpath' ;;
    path_raw) swap "$f" 'py|node) _pf=$(wpath "$2") ;;' 'py|node) : ;;' ;;
    again_all) swap "$f" '  same_work "$i" || return 0' '  return 0' ;;
    again_resend) swap "$f" 'elif ((IDEM[i])); then' 'elif true; then' ;;
    again_chunk) swap "$f" 'for ((k = 0; k < i; k++)); do [[ -f $W/$k.reused ]] || return 1; done' ':' ;;
    again_write) swap "$f" '[[ -n ${a%% *} && ${a%% *} == "${b%% *}" ]] || return 0' ':' ;;
    each_noenv) swap "$f" 'export SVAR_ITEM=$5 SVAR_INDEX=$6' 'export SVAR_INDEX=$6' ;;
    each_zero_ok) swap "$f" 'msg rt_no_items "${NAME[r]}"; EST=skipped' 'msg rt_no_items "${NAME[r]}"; EST=ok' ;;
    each_nocap) swap "$f" 'if ((n > SVAR_EACH_MAX)); then' 'if false; then' ;;
    no_crlf) swap "$f" 'if [[ $cmd == *$'"'"'\r\n'"'"'* ]]; then cmd=' 'if false; then cmd=' ;;
    cr_all) swap "$f" 'text=${text//$'"'"'\r\n'"'"'/$'"'"'\n'"'"'}' 'text=${text//$'"'"'\r'"'"'/}' ;;
    clip_head) swap "$f" 'v="$a"$'"'"'\n'"'"'"$MSG"$'"'"'\n'"'"'"$b"' 'v=$a' ;;
    clip_units) swap "$f" 'cp_count n "$v"' 'local LC_ALL=C.UTF-8; n=${#v}' ;;
    utf8_raw) swap "$f" 'if ((HAVE_ICONV)) && [[' 'if false && [[' ;;
    serve_nostop) swap "$f" $'  pid=$(<"$P.pid"); rm -f "$P.pid"\n' $'  rm -f "$P.pid"; return 0\n' ;;
    serve_blind) swap "$f" 'if [[ $(<"$P.s.code") == 0 ]]; then' 'if true; then' ;;
    again_tpl) swap "$f" '"${AGAIN[i]}" "${ARAW[i]}" "${VRAW[i]}"' '"${ARAW[i]}" "${VRAW[i]}"' ;;
    arr_copy) swap "$f" '        one_line "$@" ;;' '        local all=("$@"); one_line "${all[@]}" ;;' ;;
    no_link) swap "$f" 'if [[ -L $arg ]]; then dst=' 'if false; then dst=' ;;
    missing_translation_fallback) swap "$f" '[[ -v messages[$key] ]] || catalog_failure "$key"' \
      '[[ -v messages[$key] ]] || { [[ -v MSG_JA[$key] ]] || catalog_failure "$key"; printf -v MSG "${MSG_JA[$key]}" "$@"; return; }' ;;
    read_unbounded) swap "$f" 'reader=(timeout -k 1 "$tmo" "${reader[@]}")' 'reader=("${reader[@]}")' ;;
    one_shot_original) swap "$f" '$1 != - && -f $1' '$1 != -' ;;
    pure_reuse) swap "$f" '[[ -n $PURE_ORIG ]] && return 0' ':' ;;
    timeout_no_kill) swap_all "$f" 'timeout -k 1 "$tmo"' 'timeout "$tmo"' ;;
    notice_loud) swap_all "$f" '; } 2>"$P.notice"; rc=$?' '; }; rc=$?' ;;
    no_parallel) swap "$f" 'SVAR_PAR=${SVAR_PAR:-16}' 'SVAR_PAR=1' ;;
    wave_wall) swap "$f" '      ready_line "$i" || {' $'      ((WAVE[i] <= nextw)) || continue\n      ready_line "$i" || {' ;;
    no_deps) swap "$f" '  for d in ${DEPS[i]}; do ((DONE[d])) || return 1; done' '  :' ;;
    chunk_early) swap "$f" '  if ((ISBASH[i])); then ((DP >= i)) || return 1' '  if ((ISBASH[i])); then :' ;;
    after_chunk_early) swap "$f" '  elif ((BARR[i] >= 0)); then ((DONE[BARR[i]])) || return 1' '  elif ((BARR[i] >= 0)); then :' ;;
    brief_all) swap "$f" 'if ((SVAR_BRIEF)) && [[ $(<"$W/$i.state") == ok ]]; then emit_brief' 'if ((SVAR_BRIEF)); then emit_brief' ;;
    brief_hide_out) swap "$f" '  if [[ -n ${READERS[i]-} ]]; then' '  if true; then' ;;
    brief_hide_failed) swap "$f" '|| { hide=0; break; }; done' '|| :; done' ;;
    brief_order_counts) swap "$f" '((RECV[i] >= 0 && (PIPE[i] || EACH[i]))) && reads+=' '((RECV[i] >= 0)) && reads+=' ;;
    brief_state_counts) swap_all "$f" '[[ ${REFF[k]} == out || ${REFF[k]} == path ]] && reads+=("${IDX[$r]}")' 'reads+=("${IDX[$r]}")' ;;
    brief_emit_early) swap "$f" 'if ((SVAR_BRIEF)); then for i in ${WL[nextw]-}; do for d in ${READERS[i]-}; do ((DONE[d])) || break 3; done; done; fi' ':' ;;
    brief_keep_allow) swap "$f" 'allow_of "$i" al; ((SVAR_BRIEF)) || extra+=$al' 'allow_of "$i" al; extra+=$al' ;;
    brief_full_not_ok) swap "$f" $'  if ((SVAR_BRIEF)); then\n    # 軽い返りの ok でない行' $'  if false; then\n    # 軽い返りの ok でない行' ;;
    brief_no_actor) swap "$f" '"summary":{"state":"%s","actor":%s,"work":%s%s,"said"' '"summary":{"state":"%s"%.0s,"work":%s%s,"said"' ;;
    brief_items_full) swap "$f" 'if ((okn == tot)); then extra+=' 'if false; then extra+=' ;;
    brief_wrote_full) swap "$f" "wb=\${wb#*'\"bytes\":'}; wb=\${wb%%[,\\}]*}; " '' ;;
    brief_cwd_always) swap "$f" '[[ -f $W/$i.cwd && $(<"$W/$i.cwd") != "${SVAR_IN:-$PWD}" ]]' '[[ -f $W/$i.cwd ]]' ;;
    term_leaves_lines) swap "$f" '  stop_lines   # 0.18.1' '  :   # 0.18.1' ;;
    brief_no_work) swap "$f" '"summary":{"state":"%s","actor":%s,"work":%s%s,"said"' '"summary":{"state":"%s","actor":%s%.0s%s,"said"' ;;
    brief_no_full) swap "$f" $'  [[ -n $TRUNC ]] && extra+=",\\"truncated\\":{${TRUNC%,}}"\n  if [[ -f $W/$i.wrote ]]; then wb=' $'  :\n  if [[ -f $W/$i.wrote ]]; then wb=' ;;
    literal_off) swap "$f" '  literal_refs "$i" "$body" "$l0"' '  :' ;;
    literal_any_name) swap "$f" '[[ $nm != _ && -n ${IDX[$nm]+x} ]] && LIT' '[[ $nm != _ ]] && LIT' ;;
    again_upstream) swap "$f" '    if upstream_ran "$i"; then sn=' '    if false; then sn=' ;;
    again_upstream_wait) swap "$f" '  ((AGW[i] && TLOW < i)) && return 1' '  :' ;;
    again_upstream_skip) swap "$f" '[[ -f $W/$k.reused || $(<"$W/$k.state") == skipped ]] && continue' '[[ -f $W/$k.reused ]] && continue' ;;
    again_stale_rc) swap "$f" 'elif ((${#sent[@]} + ${#stale[@]} + ${#pipeleft[@]})); then' 'elif ((${#sent[@]} + ${#pipeleft[@]})); then' ;;
    reply_noisy) swap "$f" '          elif noisy_ok "$i"; then' '          elif false; then' ;;
    serve_probe_silent) swap "$f" '      serve_probe_note "$i"' '      :' ;;
    again_upstream_write) swap "$f" '[[ -f $W/$k.reused || $(<"$W/$k.state") == skipped ]] && continue' '[[ ( -f $W/$k.reused && ${KIND[k]} != write ) || $(<"$W/$k.state") == skipped ]] && continue' ;;
    reply_stale_cause) swap "$f" 'msg rt_stale_item "$NS${NAME[i]}" "$(<"$W/$i.stale")"; stale+=("$MSG")' 'stale+=("$NS${NAME[i]}")' ;;
    expand_no_ns) swap "$f" 'jset o "$o"; jset e "$e"; jset n "$NS${NAME[i]}"; jset a "$ACTOR"' 'jset o "$o"; jset e "$e"; jset n "${NAME[i]}"; jset a "$ACTOR"' ;;
    expand_no_voices) swap "$f" '  [[ ${KIND[i]} == svar ]] && emit_sub "$i"' '  :' ;;
    expand_no_merge) swap "$f" '    if [[ ${KIND[i]} == svar && -f $W/$i.x/.groups ]]; then' '    if false; then' ;;
    expand_no_check) swap "$f" $'    svar_check "$i"\n' $'    :\n' ;;
    expand_check_lang) swap "$f" '| SVAR_LANG=$display_lang "$BASH" "$SVAR_SELF" --plan' '| "$BASH" "$SVAR_SELF" --plan' ;;
    expand_no_records) swap "$f" '  if [[ ! -f $P.x/.counts ]]; then' '  if false; then' ;;
    expand_trust_exit) swap "$f" '  if ((er)); then msg rt_expand_failed' '  if false; then msg rt_expand_failed' ;;
    expand_unknown_ok) swap "$f" '  elif ((un)); then msg rt_expand_unknown' '  elif false; then msg rt_expand_unknown' ;;
    expand_empty_ok) swap "$f" 'msg rt_expand_empty; JST=skipped JREASON=$MSG; : >"$P.code"; return; fi' 'msg rt_expand_empty; JST=ok JREASON=$MSG; return; fi' ;;
    expand_no_depth) swap "$f" '((SUBDEPTH > SVAR_EXPAND_DEPTH)) && fail2_msg' 'false && fail2_msg' ;;
    expand_no_max) swap "$f" '((SUBDEPTH && N > SVAR_EXPAND_MAX)) && fail2_msg' 'false && fail2_msg' ;;
    expand_retry_fresh) swap "$f" 'mv -- "$sw" "$old" 2>/dev/null && compgen -G "$old/*.name" >/dev/null && prev=$old' 'mv -- "$sw" "$old" 2>/dev/null' ;;
    expand_resume_fresh) swap "$f" '[[ -n $j ]] && compgen -G "$AGAIN_FROM/$j.x/*.name" >/dev/null && SUBAGAIN=$AGAIN_FROM/$j.x' ':' ;;
    expand_no_stale) swap "$f" '[[ -n $SUBSTALE ]] && runner+=(--again-stale "$SUBSTALE")' ':' ;;
    expand_child_stale_off) swap "$f" 'elif [[ -n $AGAIN_STALE ]]; then sn=$AGAIN_STALE; fi' 'fi' ;;
    expand_timeout_err) swap "$f" $'  if [[ ( $rc == 124 || $rc == 137 ) && -n ${TMO[i]} ]]; then msg rt_timeout; JST=unknown JREASON=$MSG; return; fi\n  if [[ ! -f $P.x/.counts ]]' $'  if [[ ! -f $P.x/.counts ]]' ;;
    expand_as_bash) swap "$f" '      if ((!SUBDEPTH)); then' '      if true; then' ;;
    expand_no_reply_out) swap "$f" $'if [[ -n $rp ]]; then printf \'%s\\n\' "$rp" >"$P.out"; else : >"$P.out"; fi' ': >"$P.out"' ;;
    hello_no_tty) swap "$f" '  [[ -t 0 ]] || fail2_msg "$HELLO_LNO" parse_hello_tty' '  :' ;;
    hello_no_sudo) swap "$f" '    "$su" -k -p "$p" true || fail2_msg' '    true || fail2_msg' ;;
    hello_child_ok) swap "$f" '        ((SUBDEPTH)) && fail2_msg "$LNO" parse_hello_child' '        :' ;;
    hello_reason_always) swap "$f" '  if ((HUMAN)) && [[ ${LINE:POS:1} != '"'('"' ]]; then msg rt_human_reason' '  if true && [[ ${LINE:POS:1} != '"'('"' ]]; then msg rt_human_reason' ;;
    hello_again_always) swap "$f" '((IDEM[i] || HUMAN)) || fail2_msg' 'true || fail2_msg' ;;
    hello_plan_flag) swap "$f" '((HUMAN)) && hj="\"human\":true,\"human_from\":$HELLO_LNO,"' ':' ;;
    hello_up_no_check) swap "$f" '((HUMAN && !SUB_HUMAN)) && human_check' '((HUMAN && !SUB_HUMAN && !HELLO_KEEPS_ACTOR)) && human_check' ;;
    hello_up_retro) swap "$f" 'HUMAN=1 HELLO_LNO=$LNO HUMAN_FROM=$N HELLO_KEEPS_ACTOR=1' 'HUMAN=1 HELLO_LNO=$LNO HUMAN_FROM=0 HELLO_KEEPS_ACTOR=1' ;;
    hello_up_twice) swap "$f" '((!HUMAN)) || fail2_msg "$LNO" parse_hello_twice "$HELLO_LNO"' ':' ;;
    hello_up_child_ok) swap "$f" '((!SUBDEPTH)) || fail2_msg "$LNO" parse_hello_child' ':' ;;
    hello_up_heredoc) swap "$f" 'if [[ $LINE =~ $RE_HELLO || $LINE =~ $RE_ACTOR ]] && bare_complete; then' 'if [[ $LINE =~ $RE_HELLO || $LINE =~ $RE_ACTOR ]]; then' ;;
    actor_late_ok) swap "$f" '[[ $LINE =~ $RE_ACTOR ]] && fail2_msg "$LNO" parse_actor_late' ':' ;;
    sub_human_alone) swap "$f" '((SUB_HUMAN && !SUBDEPTH)) && fail2_msg 0 rt_sub_human_alone' ':' ;;
    sub_human_all_lines) swap "$f" '((HUMAN && hi >= HUMAN_FROM)) && runner+=' '((HUMAN)) && runner+=' ;;
    hello_up_rename) swap "$f" '((HELLO_KEEPS_ACTOR)) && return 0' ':' ;;
    hello_up_no_record) swap "$f" '((HUMAN)) && aj+=",\"human\":true,\"human_from\":$HELLO_LNO,\"sudo_user\":$uj"' '((HUMAN)) && aj+=",\"human\":true"' ;;
    locale_lost) swap_all "$f" 'if ((CALLER_LC_SET)); then export LC_ALL=$CALLER_LC; else unset LC_ALL; fi' ':' ;;
    hold_name_unset) swap "$f" "&& HELD[\$h]=''; done" '&& unset "HELD[$h]"; done' ;;
    hold_alone_overtaken) swap "$f" '      if ((star >= 0)) && [[ " ${NEED[star]-} " != *" $i "* ]]; then continue; fi' '      :' ;;
    hold_alone_need_none) swap "$f" '[[ -n ${RV[j]-} ]] && NEED[i]+=" $j"' ':' ;;
    wait_cycle_off) swap "$f" '      if [[ -n ${RV[u]-} ]] || ((u <= RLO)); then wait_cycle "$u" "$v"; fi' '      :' ;;
    block_graph_last) swap "$f" 'for d in ${BWAIT[i]-}; do printf' 'for d in $((i - 1)); do ((i > 0)) && printf' ;;
    block_plan_none) swap "$f" 'for d in ${BWAIT[i]-}; do jset n' 'for d in ; do jset n' ;;
    barrier_plan_hidden) swap "$f" '    elif ((BARR[i] >= 0)) && [[ " ${DEPS[i]} " != *" ${BARR[i]} "* ]]; then jset n' '    elif false; then jset n' ;;
    child_hold_unlifted) swap "$f" '    [[ $l == svar-holds* ]] && lift_holds "$i" "$l"' '    :' ;;
    esc_reject_unknown) swap "$f" '        *) out+='\''\'\''; ((POS++)); continue ;;' '        *) fail2 "$LNO" escape ;;' ;;
    esc_drop_backslash) swap "$f" '        *) out+='\''\'\''; ((POS++)); continue ;;' '        *) out+=$n ;;' ;;
    esc_form_feed) swap "$f" '        n) out+=$'\''\n'\'' ;; t) out+=$'\''\t'\'' ;;' '        n) out+=$'\''\n'\'' ;; t) out+=$'\''\t'\'' ;; f) out+=$'\''\f'\'' ;;' ;;
    esc_slash) swap "$f" '        '\''"'\'') out+='\''"'\'' ;; '\''\'\'') out+='\''\'\'' ;;' '        '\''"'\'') out+='\''"'\'' ;; '\''\'\'') out+='\''\'\'' ;; '\''/'\'') out+='\''/'\'' ;;' ;;
    esc_u_strict) swap "$f" '           else out+='\''\'\''; ((POS++)); continue; fi ;;' '           else fail2 "$LNO" escape; fi ;;' ;;
    esc_no_newline) swap "$f" '        n) out+=$'\''\n'\'' ;; t)' '        t)' ;;
    read_pipe_twice) swap "$f" '  if [[ $1 == - || ! -f $1 ]]; then' '  if [[ $1 == - ]]; then' ;;
    nul_ignored) swap "$f" 'do ((++nul)); done' 'do :; done' ;;
    fix_pipe_off) swap "$f" '  pipe_known "$i" "$P" "${ps[@]}" && return 0' ':' ;;
    pipe_known_auto_only) swap "$f" '  pipe_known "$i" "$P" "${ps[@]}" && return 0' '  [[ $FIX_MODE == auto ]] && pipe_known "$i" "$P" "${ps[@]}" && return 0' ;;
    pipe_known_shadow) swap "$f" '    pipe_shadowed "${PNM%% *}" "$P.pipe" && return 1' '    :' ;;
    pipe_trap_names) swap "$f" 'declare -F; alias -p; ' '' ;;
    fix_pipe_answers) swap "$f" '    grep|egrep|fgrep|zgrep|zegrep|zfgrep|xzgrep|bzgrep|rg|ag|ack|pgrep|diff|cmp|test|'\''['\''|expr|which|'\''git grep'\''|'\''git diff'\'') return 0 ;;' '    '\'''\'') return 0 ;;' ;;
    fix_pipe_partial) swap "$f" '  case $1 in ls|find|du|stat|file|locate|tree) return 0 ;; esac' '  :' ;;
    fix_pipe_closes) swap "$f" '    head|true|:|read|exit) return 0 ;;' '    '\'''\'') return 0 ;;' ;;
    fix_pipe_guess) swap "$f" '  ((${#s} == want - 1)) || return 1' '  :' ;;
    fix_pipe_dyn) swap "$f" '    ((PWDYN[k])) && return 0' '    :' ;;
    fix_pipe_bp) swap "$f" '[[ -s $P.err ]] && grep -Eq '\''Broken pipe|BrokenPipeError|EPIPE'\'' "$P.err" && bp=1' ':' ;;
    fix_pipe_ok_note) swap "$f" 'if [[ -n $ans ]]; then msg rt_pipe_left_answered "$ans"; JREASON=$MSG; fi' ':' ;;
    *) echo "知らない壊し方: $1"; return 1 ;;
  esac || { echo "壊せなかった（置き換えが当たらない）: $1"; return 1; }
  cmp -s "$HERE/bin/svar" "$f" && { echo "壊せなかった（置き換えが当たらない）: $1"; return 1; }
  bash -n "$f" || { echo "壊した写しが構文で落ちる（試しにならない）: $1"; return 1; }
  return 0
}
ALL='term_leaves_lines fix_default_off fix_default_on fix_ignore_env fix_auto_plan fix_auto_clean fix_ignore_noauto fix_runs_preview fix_auto_guard fix_reports_no_rule read_unbounded one_shot_original pure_reuse timeout_no_kill notice_loud no_parallel wsl_argv sh_argv no_expect no_verify no_guard space_class timeout_ok no_len no_split no_edge no_sha no_argv_sha no_stray no_native no_hop block_interp block_trim no_pipe no_strict no_reason no_empty no_pure no_open no_cont no_barrier no_pad no_args actor_any no_in write_corrupt write_blind path_raw again_all again_resend again_chunk again_write each_noenv each_zero_ok each_nocap no_crlf cr_all clip_head clip_units utf8_raw serve_nostop serve_blind again_tpl arr_copy no_link wpath_c missing_translation_fallback serve_norecheck serve_probe_late serve_orphan serve_noguard serve_nokill serve_died_ok pure_copy pure_rel wave_wall no_deps chunk_early after_chunk_early brief_all brief_hide_out brief_hide_failed brief_order_counts brief_state_counts brief_emit_early brief_keep_allow brief_full_not_ok brief_no_actor brief_items_full brief_wrote_full brief_cwd_always brief_no_work brief_no_full literal_off literal_any_name again_upstream again_upstream_wait again_upstream_skip again_stale_rc reply_noisy serve_probe_silent again_upstream_write reply_stale_cause expand_no_ns expand_no_voices expand_no_merge expand_no_check expand_check_lang expand_no_records expand_trust_exit expand_unknown_ok expand_empty_ok expand_no_depth expand_no_max expand_retry_fresh expand_resume_fresh expand_no_stale expand_child_stale_off expand_timeout_err expand_as_bash expand_no_reply_out locale_lost hello_no_tty hello_no_sudo hello_child_ok hello_reason_always hello_again_always hello_plan_flag hello_up_no_check hello_up_retro hello_up_twice hello_up_child_ok hello_up_heredoc actor_late_ok sub_human_alone sub_human_all_lines hello_up_rename hello_up_no_record anno_drop anno_nonstmt anno_eof anno_known_only anno_line_stmt anno_any_at hold_ignored hold_take_none hold_alone_ignored hold_alone_late rescue_unknown_ok rescue_counts_failed rescue_always rescue_reads_out tx_no_stage tx_commit_on_fail tx_no_wait tx_emit_early tx_rollback_keep_out tx_serve_ok staged_any graph_no_op expand_rescued_lost tx_expect_skip tx_commit_unheld resv_ignored piped_as_done pipe_left_off pipe_left_sigpipe pipe_left_env_leak pipe_left_user_env pipe_left_shape_newline pipe_left_observed_any after_ignored after_stale_all undo_as_rescue undo_any_line tx_up_commit tx_up_drop said_off native_noconv lang_flag_ignored hold_name_unset hold_alone_overtaken hold_alone_need_none wait_cycle_off block_graph_last block_plan_none barrier_plan_hidden child_hold_unlifted esc_reject_unknown esc_drop_backslash esc_form_feed esc_slash esc_u_strict esc_no_newline nul_ignored read_pipe_twice fix_pipe_off pipe_known_auto_only pipe_known_shadow pipe_trap_names fix_pipe_answers fix_pipe_partial fix_pipe_closes fix_pipe_guess fix_pipe_dyn fix_pipe_bp fix_pipe_ok_note'
# Every documented mutation must participate in a full run.
for k in "${!WHY[@]}"; do
  [[ " $ALL " == *" $k "* ]] || { printf 'Mutation missing from ALL: %s\n' "$k" >&2; exit 1; }
done
red=0 green=0 miss=0 MISSED=() GREEN=()
for k in ${SVAR_MUT:-$ALL}; do
  mut "$k" || { ((miss++)); MISSED+=("$k"); continue; }
  log=$M/$k.log
  suite=${SVAR_MUT_SUITE:-$HERE/tests/test.sh}; [[ $k == serve_orphan ]] && suite=$HERE/tests/service-cleanup.sh
  [[ $k == fix_* ]] && suite=$HERE/tests/fix.sh
  SVAR_FAIL_FAST=1 SVAR=$M/$k timeout "${SVAR_MUT_TIMEOUT:-240}" bash "$suite" >"$log" 2>&1; rc=$?
  if ((rc == 1)) && grep -q '^落ちた:' "$log"; then
    ((red++)); printf '赤 %s\n' "$k"
  elif ((rc == 0)); then
    ((green++)); GREEN+=("$k"); printf '緑 %s\n' "$k"
  else
    ((miss++)); MISSED+=("$k"); printf '検査不成立 %s exit=%s log=%s\n' "$k" "$rc" "$log"
  fi
done
printf '\n壊した %s 通りのうち 赤 %s / 緑 %s / 壊せなかった %s（%s）\n' "$((red + green + miss))" "$red" "$green" "$miss" "$(bash --version | head -1)"
((green)) && printf '緑: %s\n' "${GREEN[*]}"
unexpected=0
for k in "${GREEN[@]}"; do
  # 端末のある root の柵でだけ赤になる壊し方（root でない機体では緑が正しい）/ red only under the root terminal checks
  if ((EUID != 0)); then case $k in sub_human_all_lines|hello_up_rename|hello_up_no_record) continue ;; esac; fi
  case "${OSTYPE:-}:$k" in
    msys*:no_link|cygwin*:no_link|msys*:hello_no_sudo|cygwin*:hello_no_sudo) ;;
    # notice_loud: WSL の timeout は KILL で自分ごと落ちないので、知らせはもともと出ない（緑が正しい）
    linux*:wsl_argv|linux*:notice_loud|linux*:native_noconv|linux*:space_class|linux*:no_edge|linux*:no_native|linux*:no_hop|linux*:path_raw|linux*:clip_units|linux*:arr_copy|linux*:wpath_c) ;;
    *) printf 'UNEXPECTED SURVIVOR %s\n' "$k"; unexpected=1 ;;
  esac
done
((unexpected == 0)) || exit 1
((miss == 0)) || { printf '壊せなかった: %s\n' "${MISSED[*]}"; exit 1; }

exit 0
