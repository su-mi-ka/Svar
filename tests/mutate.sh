#!/usr/bin/env bash
# 柵が本当に効くかを見る。bin/svar を一か所ずつ壊した写しを作り、tests/test.sh が赤になるかを数える。
# 置き換えが当たらなかった写しは「壊せなかった」と出し、緑にも赤にも数えない（最後に終了 1）。
#   bash tests/mutate.sh            # 全部
#   SVAR_MUT="no_pure no_in" bash tests/mutate.sh   # 選んだ物だけ
#   SVAR_MUT_FOCUS=0 bash tests/mutate.sh           # 対象節を先に走らせず、従来の検査を直接実行
#   SVAR_MUT_JOBS=1 bash tests/mutate.sh            # 一本ずつ（既定は CPU の数だけ並べる）
#   SVAR_MUT_CONFIRM_GREEN=1 bash tests/mutate.sh   # この機体で緑が正しい壊し方も、全部の柵を走らせて確かめる
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
M=$(mktemp -d "${TMPDIR:-/tmp}/svarmut.XXXXXX")
declare -A WHY=(
  [rv_no_script]='置き場に記術を残さない（置き場だけでは続きを走らせられない）'
  [rv_fresh_run]='置き場を渡しても前の走りを見ずに、最初から走らせる（通った行を二度走らせる）'
  [rv_in_lost]='続きの走りが、前の走りの作業の場所（--in）を忘れる'
  [rv_cwd_lost]='続きの走りが、前の走りを起こした場所へ移らない（打った場所で仕事が変わる）'
  [rv_args_lost]='続きの走りが、記術の引数を忘れる'
  [rv_with_ignored]='--with の文を、名前の合う文と置き換えない（直しが効かない）'
  [rv_with_marks_left]='文の最初の行を印だけの行まで広げない（直した後に、古い印の行が残る）'
  [rv_with_body_left]='文の最後の行をヒアドキュメントの終わりまで広げない（直した後に、古い中身が残る）'
  [rv_with_bash_ok]='--with の素の bash の行を断らずに、黙って捨てる'
  [rv_with_seam_open]='残した記術と直しの境目で素の bash を閉じない（直しの素の行が、最後の塊に紛れる）'
  [rv_with_twice_ok]='--with の中で同じ名前を二度付けても通す'
  [rv_with_plain_ok]='名乗りの無い素の bash の走りにも --with を通す（何も直さずに走る）'
  [rv_line_from_cat]='--with の誤りを、直しの行番号ではなく、つないだ記術の行番号で言う'
  [rv_with_must_run]='--with に書いた文でも、字が前と同じなら走らせ直さない'
  [rv_stopped_silent]='止められた svar が、置き場を返さずに黙って終わる（0.24.6 までの形）'
  [rv_stopped_noise]='結果を残さずに終わった行の状態を、無いファイルから読みに行く（誤りの字が標準エラーへ漏れる）'
  [rv_stopped_no_voices]='止められた svar が、終わっていた行の声を出さない（返りに途中が無い）'
  [rv_stopped_tx_voice]='止められた svar が、組（@tx）が決まる前の行の声も出す（まだ書いていない write を ok と言う）'
  [rv_stopped_no_running]='止められた svar が、走っていた行の名前を返さない'
  [rv_stopped_twice]='出した声を控えない（止められた時に、もう出した行の声を二度出す）'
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
  [notice_loud]='時間切れの子を包まず、bash の「Killed」の知らせを svar の中身ごと標準エラーへ出す（0.24.1 の前へ戻す）'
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
  [fix_pipe_guess]='並びが二つある台本でも、最初の並びの名で当て推量する（0.24.0: 引用の中の | は読める）'
  [fix_pipe_dyn]='$x のように走るまで決まらない名を、名として読む'
  [fix_pipe_bp]='Broken pipe（右が先に閉じた）を通らなかったと言い切る'
  [fix_pipe_ok_note]='grep の 0 件を ok にした訳を書かない'
  [law_rescue_chain]='拾い直しの拾い直しが、最初の受け手まで届かない（0.23.3 の形）'
  [law_rescue_order]='先に見た拾い直しだけで決める（@undo とふつうの拾い直しの、書いた順で終了コードが変わる。0.23.3 の形）'
  [law_rescue_inside]='拾えた展開の中の通らなかった行を、通らなかった側に並べたままにする'
  [law_inside_unknown]='拾えた展開の中に残った未確認を数えない（未確認が ok に化ける）'
  [law_inside_unknown_deep]='子の中の拾えた展開に残った未確認を、親が数えない'
  [law_spaced_op]='空白を挟んだ ?. と . を読まない（認める側と読む側が食い違う。0.23.3 の形）'
  [law_pipe_quote]='引用の中の | を、並びの区切りとして読む'
  [law_pipe_heredoc]='ヒアドキュメントの中身の | を、並びとして読む'
  [law_pipe_compound]='( … ) で始まる並びの左を、中の最初の語の命令として判じる'
  [pl_argv]='表の言語へ、中身を引数で渡す（ファイルで渡さない）'
  [pl_suffix_lost]='表の言語のファイルに、拡張子を付けない'
  [pl_alias_lost]='言語の別名を、文として認めても解けないままにする'
  [pl_override_ignored]='SVAR_<名> の差し替えを見ない'
  [pl_first_args]='二つ目の候補が見つかっても、一つ目の候補の引数を付ける（kotlinc が在る機体では緑が正しい）'
  [pl_pwsh_no_bom]='PowerShell の台本に BOM を付けない（5.1 が ANSI で読む）'
  [pl_php_no_tag]='PHP の中身に <?php を足さない（中身が字のまま出てしまう）'
  [pl_cmd_no_wrap]='cmd の台本を、文字コードを切り替える包みなしで呼ぶ（Windows でだけ効く。Linux では緑が正しい）'
  [pl_missing_ok]='道具が無い言語の行を、終了 0 にする'
  [pl_comment_sign]='表の言語の注釈の印を見ない（どの言語も # を注釈と読む）'
  [pl_strict_any]='@strict を、sh・wsl でない言語にも通す'
  [empty_option_ok]='本体の印（--again・--in・--as）の空の値を、付けなかったのと同じにする（イシュー #1 の前へ戻す）'
  [empty_c_option_ok]='一行の口の印（--expect・--len・--sha256 など）の空の値を通す（柵が黙って外れる）'
  [missing_value_loops]='一行の口の印で値の付け忘れを見ない（shift 2 が通らずに回るか、unbound で終了 1）'
  [bom_kept]='記術の頭の BOM を読み飛ばさない（0.24.2 の前へ戻す）'
  [bom_pure_orig]='BOM を外した素の bash のファイルを、元の道のまま走らせる'
  [underscore_lost]='sh の行の頭の $_ を控えずに、罠の EXIT のまま残す（0.24.2 の前へ戻す）'
  [underscore_user_lost]='呼んだ人の BASH_ENV の最後の命令が残した $_ を拾わない'
  [underscore_trap_dropped]='呼んだ人の BASH_ENV が置いた RETURN の罠まで外す'
  [empty_pattern_ok]='@expect("")・@reject("") を通す（何も確かめない柵の形だけが残る）'
  [i243_write_judge]='--again で書き直さない write に @expect・@reject を通さない（issue #2 の前へ戻す）'
  [i243_epipe_any]='標準エラーに Broken pipe の字があれば、| の左のどの終了も免じる（issue #3 の前へ戻す）'
  [i243_epipe_rust]='Rust の書き手が閉じられて終わる 101 を、Broken pipe の終わり方に数えない'
  [i243_judge_expect]='@expect の grep が終了 2 以上でも ok にする（issue #4 の前へ戻す）'
  [i243_judge_reject]='@reject の grep が終了 2 以上でも ok にする（issue #4 の前へ戻す）'
  [i243_same_file_rc]='cmp が比べられなかった時を「違う」と読み、外へ効く行を --again で二度走らせる（issue #4 の前へ戻す）'
  [i243_uncompared_rerun]='比べられなかった行を、読むだけの行でなくても走らせ直す'
  [i243_no_need_tools]='grep・cmp が無くても止めずに走らせる（issue #4 の前へ戻す。PATH から一つだけ外す柵は Windows では組めないので緑が正しい）'
  [i243_fail2_extra]='止まった時の JSON に欠けた道具の名前を載せない（Windows では緑が正しい）'
  [i243_skipw_off]='--again で、組の確定を待つ上の行も待つ（待ちが輪になる。issue #5 の前へ戻す）'
  [i243_skipw_upstream]='--again で、まだ終わっていない上の行（この行を待つ行）を、走り直した行に数える'
  [i243_anno_after]='単独の行の @after() を印と読まない（issue #6 の前へ戻す）'
  [i243_anno_undo]='単独の行の @undo を印と読まない（issue #6 の前へ戻す）'
  [i244_read_dash]='名前が - のファイルの代わりに標準入力を読む'
  [i246_watch_off]=$'途中の | の左を見ない（0.24.5 まで・issue #7）'
  [i246_leftover_dark]=$'見終えた並びの残りまで、名の読めない左に数える'
  [i246_match_any]=$'控えた命令の字を、台本と照らさずに名に使う'
  [i246_never_settle]=$'最後の | の名が控えから読めても unknown のままにする'
  [i246_hidden_seen]=$'罠から見えない | まで見たと言う'
  [i246_underscore]=$'見張りの罠が $_ を戻さない'
  [i246_xtrace]=$'-x の台本にも見張りの罠を置く'
  [i246_path_short]=$'道つきの名を、どこの物でも短い名で読む（issue #8）'
  [i246_sudo_answer]=$'sudo の終了 1 を後ろの命令の答えと読む（issue #8）'
  [i246_fix_dot_only]=$'--fix が | と |* に ?| を勧めない（issue #9）'
  [i245_mark_after_eq]='= のすぐ後の印を文と認めない（素の bash の行になって 127。0.24.4 まで）'
  [i245_typo_to_bash]='= のすぐ後の書き間違えた印を素の bash へ流す（ほかの行は走る）'
  [i245_mark_unread]='= のすぐ後の印を読まない'
  [i245_tail_unnamed]='文の終わりの印に、置く所を言わない'
  [i244_err_newline]='標準エラーを書き戻す時に末尾の改行を足す'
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
    no_expect) swap "$f" '  if [[ -n ${EXPR[i]} ]]; then' '  if false; then' ;;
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
    anno_any_at) swap "$f" 'RE_ANNO_ONLY="^@(${MARKS})(' 'RE_ANNO_ONLY="^@([a-z_]+)(' ;;
    hold_ignored) swap "$f" '      if ! hold_free "$i"; then' '      if false; then' ;;
    hold_take_none) swap "$f" '      hold_take "$i"' '      :' ;;
    hold_alone_ignored) swap "$f" '((running == 0)) || return 1' ':' ;;
    hold_alone_late) swap "$f" "[[ \" \${HOLD[i]} \" == *' * '* ]] && break; continue;" 'continue;' ;;
    rescue_unknown_ok) swap "$f" '      err) ;;' '      err|unknown) ;;' ;;
    rescue_counts_failed) swap "$f" 'if [[ -n ${REC[i]-} ]]; then ((cres++))' 'if false; then ((cres++))' ;;
    rescue_always) swap "$f" $'  if ((RESC[i])); then\n    # 拾い直すのは' $'  if false; then\n    # 拾い直すのは' ;;
    rescue_reads_out) swap "$f" '((PIPE[i] && RESC[i])) && inp=$W/$r.err' ':' ;;
    after_ignored) swap "$f" 'for d in ${AFT[i]-}; do ((DONE[d])) || return 1;' 'for d in ${AFT[i]-}; do :;' ;;
    after_stale_all) swap "$f" 'if ((${AFTSET[$1]-0})); then read -ra ks' 'if ((0)); then read -ra ks' ;;
    undo_as_rescue) swap "$f" 'if ((${UNDO[i]-0})); then UND[d]=1' 'if false; then UND[d]=1' ;;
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
    pipe_left_user_env) swap "$f" ": \"\$__svar_u\"; . \"\$__svar_ub\"" ": \"\$__svar_u\"; :" ;;   # 0.24.2: 読む所が if の塊になったので、読む一手を外す
    pipe_left_shape_newline) swap "$f" '([[:space:]\;\)\&\|]|$) ]] || return 1' '([[:blank:]\;\)\&\|]|$) ]] || return 1' ;;
    pipe_left_observed_any) swap "$f" '((${#ps[@]} > 2)) && pipe_seq "$t" "$((${#ps[@]} - 1))" && return 1' '((${#ps[@]} > 2)) && return 1' ;;
    staged_any) swap "$f" '|| fail2_msg "$LNO" parse_staged_not_tx "${NAME[$1]}"; }' '|| :; }' ;;
    graph_no_op) swap "$f" "((RESC[i])) && { op='!.'; ((PIPE[i])) && op='!|'; }" ':' ;;
    expand_rescued_lost) swap "$f" '"$csk" "$cres" "$cunin" >"$W/.counts"' '"$csk" 0 "$cunin" >"$W/.counts"' ;;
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
    path_raw) swap "$f" '      *) _pf=$(wpath "$2") ;;' '      *) : ;;' ;;
    again_all) swap "$f" '  same_work "$i"; sw=$?' '  return 0' ;;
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
    timeout_no_kill) swap_all "$f" '-k 1 "$tmo"' '"$tmo"' ;;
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
    again_upstream_wait) swap "$f" '  if ((AGW[i] && TLOW < i)); then' '  if false; then' ;;
    again_upstream_skip) swap "$f" '[[ -f $W/$k.reused || $(<"$W/$k.state") == skipped ]] && continue' '[[ -f $W/$k.reused ]] && continue' ;;
    again_stale_rc) swap "$f" 'unknown) ((cun++, unk += 1)); if [[ -f $W/$i.stale ]]; then msg' 'unknown) ((cun++)); [[ -f $W/$i.stale ]] || ((unk += 1)); if [[ -f $W/$i.stale ]]; then msg' ;;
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
    expand_unknown_ok) swap "$f" '  elif ((un + ${ui:-0})); then msg rt_expand_unknown' '  elif false; then msg rt_expand_unknown' ;;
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
    fix_pipe_guess) swap "$f" '  ((multi == 1 && ${#found[@]} == want)) || return 1' '  ((${#found[@]})) || return 1' ;;
    fix_pipe_dyn) swap "$f" '    ((PWDYN[k])) && return 0' '    :' ;;
    fix_pipe_bp) swap "$f" '[[ -s $P.err ]] && grep -Eq '\''Broken pipe|BrokenPipeError|EPIPE'\'' "$P.err" && bp=1' ':' ;;
    fix_pipe_ok_note) swap "$f" 'if [[ -n $ans ]]; then msg rt_pipe_left_answered "$ans"; JREASON=$MSG; fi' ':' ;;
    law_rescue_chain) swap "$f" '[[ $st == ok || ( $st == err && -n ${REC[i]-} ) ]] || continue' '[[ $st == ok ]] || continue' ;;
    law_rescue_order) swap "$f" 'if ((${UNDO[i]-0})); then UND[d]=1 UNDBY[d]="$i ${UNDBY[d]-}"; else' 'if [[ -n ${REC[d]-}${UND[d]-} ]]; then :; elif ((${UNDO[i]-0})); then UND[d]=1 UNDBY[d]="$i ${UNDBY[d]-}"; else' ;;
    law_rescue_inside) swap "$f" 'failed) if [[ -n ${REC[i]-} ]]; then msg rt_rescued_inside' 'failed) if false; then msg rt_rescued_inside' ;;
    law_inside_unknown) swap "$f" '((${cx_un:-0} + ${cx_ui:-0})) && ((unk += 1, cunin += 1))' ':' ;;
    law_inside_unknown_deep) swap "$f" 'elif ((un + ${ui:-0})); then msg rt_expand_unknown "$t" "$((un + ${ui:-0}))"' 'elif ((un)); then msg rt_expand_unknown "$t" "$un"' ;;
    law_spaced_op) swap "$f" $'      elif [[ ${LINE:POS:2} == \'?.\' ]]; then COND[i]=1; ((POS += 2))\n      elif [[ ${LINE:POS:1} == \'.\' ]]; then ((POS++))\n      else fail2_msg "$LNO" parse_expected_call' $'      else fail2_msg "$LNO" parse_expected_call' ;;
    law_pipe_quote) swap "$f" $'      "\'") stack+=(S); cur+=$c ;;' $'      "\'") cur+=$c ;;' ;;
    law_pipe_heredoc) swap "$f" '          hd+=("$dw"); hds+=("$ds")' '          :' ;;
    law_pipe_compound) swap "$f" $'      \'(\'*|\'{\'|\'}\'*|case|for|select|function|\'[[\'|coproc|esac|done|fi|in) return 0 ;;\n' '' ;;
    pl_argv) swap "$f" 'runner=("$exe" "${FI_ARGS[@]}" "$f") ;;' 'runner=("$exe" "${FI_ARGS[@]}" "$arg") ;;' ;;
    pl_suffix_lost) swap "$f" 'src=$sd/svar_${sb//[!A-Za-z0-9]/_}$suffix' 'src=$sd/svar_${sb//[!A-Za-z0-9]/_}' ;;
    pl_alias_lost) swap "$f" 'for _l1 in ${_la//,/ }; do LANG_OF[$_l1]=$_ln; LANG_CALLS+="|$_l1"; done' 'for _l1 in ${_la//,/ }; do LANG_CALLS+="|$_l1"; done' ;;
    pl_override_ignored) swap "$f" '_fi_v=SVAR_${1^^}; _fi_env=${!_fi_v:-}' '_fi_v=SVAR_${1^^}; _fi_env=' ;;
    pl_first_args) swap "$f" $'    FI_ARGS=("${_fi_w[@]:1}")\n    printf -v "$2" \'%s\' "$_fi_p"; return 0' $'    read -r -a _fi_w <<<"${_fi_list[0]}"; FI_ARGS=("${_fi_w[@]:1}")\n    printf -v "$2" \'%s\' "$_fi_p"; return 0' ;;
    pl_pwsh_no_bom) swap "$f" $'then printf \'\\xef\\xbb\\xbf%s%s\\n\' "$PWSH_PRE" "$arg" >"$src"' $'then printf \'%s%s\\n\' "$PWSH_PRE" "$arg" >"$src"' ;;
    pl_php_no_tag) swap "$f" $'elif [[ $kind == php && $arg != \'<?\'* ]]; then' 'elif false; then' ;;
    pl_cmd_no_wrap) swap "$f" $'        if ((ONWIN)); then\n          # 包み:' $'        if false; then\n          # 包み:' ;;
    pl_missing_ok) swap "$f" $': >"$P.out"; printf \'%s\' 127 >"$P.code"; return' $': >"$P.out"; printf \'%s\' 0 >"$P.code"; return' ;;
    pl_comment_sign) swap "$f" '  [[ -n ${LANG_HOW[$1]+x} ]] && c=${LANG_CMT[$1]}' '  :' ;;
    pl_strict_any) swap "$f" 'if ((STRICT[i])) && [[ $C_KIND != sh && $C_KIND != wsl ]]; then fail2_msg "$LNO" parse_strict_call; fi' ':' ;;
    empty_option_ok) swap "$f" '[[ -n ${!n} ]] || fail2_msg 0 rt_empty_option_value "$a"' ':' ;;
    empty_c_option_ok) swap "$f" '[[ -n $2 ]] || fail2_msg 0 rt_empty_option_value "$1"' ':' ;;
    missing_value_loops) swap_all "$f" '(($# >= 2)) || fail2_msg 0 rt_missing_option_value "$1"' ':' ;;
    bom_kept) swap "$f" 'then text=${text#' 'then : ${text#' ;;
    bom_pure_orig) swap "$f" '((!crlf && !bom))' '((!crlf))' ;;
    underscore_lost) swap "$f" "PIPE_ENV='__svar_u=\$_;" "PIPE_ENV='__svar_u=EXIT;" ;;
    underscore_user_lost) swap "$f" "trap '\\''__svar_u=\$_'\\'' RETURN; " ': ; ' ;;
    underscore_trap_dropped) swap "$f" '&& trap - RETURN; fi' '; trap - RETURN; fi' ;;
    empty_pattern_ok) swap "$f" '[[ -n $2 ]] || fail2_msg "$LNO" parse_empty_pattern "$1"' ':' ;;
    i243_write_judge) swap "$f" $'    judge_output "$i" "$W/$i"\n    if [[ $JST != ok ]]; then AST=$JST AREASON=$JREASON; return 0; fi\n' '' ;;
    i243_epipe_any) swap "$f" '((bp)) && [[ $s == 1 || $s == 101 || $s == 120 ]] && continue' '((bp)) && continue' ;;
    i243_epipe_rust) swap "$f" '$s == 1 || $s == 101 ||' '$s == 1 ||' ;;
    i243_judge_expect) swap "$f" 'elif ((rc > 1)); then msg rt_judge_unchecked @expect "$rc"; JST=unknown JREASON=$MSG; fi' 'elif ((rc > 1)); then :; fi' ;;
    i243_judge_reject) swap "$f" 'elif ((rc > 1)); then msg rt_judge_unchecked @reject "$rc"; JST=unknown JREASON=$MSG; fi' 'elif ((rc > 1)); then :; fi' ;;
    i243_same_file_rc) swap "$f" 'case $? in 0) return 0 ;; 1) return 1 ;; *) return 2 ;; esac' 'case $? in 0) return 0 ;; *) return 1 ;; esac' ;;
    i243_uncompared_rerun) swap "$f" '  ((sw == 1)) && return 0' '  ((sw)) && return 0' ;;
    i243_no_need_tools) swap "$f" $'  need_tools grep cmp\n' '' ;;
    i243_fail2_extra) swap "$f" ' "${FAIL2_EXTRA:+,$FAIL2_EXTRA}"' ' ""' ;;
    i243_skipw_off) swap "$f" '((far[j] >= i)) && SKIPW[i]+=" $j"' ':' ;;
    i243_skipw_upstream) swap "$f" $'    [[ " ${SKIPW[$1]-} " == *" $k "* ]] && continue\n' '' ;;
    i243_anno_after) swap "$f" '|tx|after|undo'\''' '|tx|undo'\''' ;;
    i243_anno_undo) swap "$f" '|tx|after|undo'\''' '|tx|after'\''' ;;
    i244_read_dash) swap "$f" 'reader=(cat ./-)' 'reader=(cat -- -)' ;;
    i246_watch_off) swap "$f" $'watch=1; : >"$P.pipe.log"; fi' $'watch=; fi' ;;
    i246_leftover_dark) swap "$f" $'elif [[ ${f[0]} == N ]]; then x=dark; fi' $'else x=dark; fi' ;;
    i246_match_any) swap "$f" $'      if pipe_match "${#ps[@]}" "${f[@]:2}"; then' $'      if [[ ${f[2]-} ]]; then' ;;
    i246_never_settle) swap "$f" $'if [[ ${x% *} == "$tail" ]]; then rm' $'if false; then rm' ;;
    i246_hidden_seen) swap "$f" $'&& ((!PHID)); then' $'; then' ;;
    i246_underscore) swap "$f" $'"$BASH_COMMAND"; : "$__svar_u"' $'"$BASH_COMMAND"; : x' ;;
    i246_xtrace) swap "$f" $'set[[:blank:]]+-[[:alnum:]]*[xT] ]] && return 1' $'set[[:blank:]]+-[[:alnum:]]*[xT] ]] && :' ;;
    i246_path_short) swap "$f" $'    if [[ $w == */* ]]; then\n' $'    w=${w##*/}\n    if [[ $w == */* ]]; then\n' ;;
    i246_sudo_answer) swap "$f" $'((PNSU)) && [[ $s == 1 ]] && return 1' $':' ;;
    i246_fix_dot_only) swap "$f" $'if ((r >= 0 && !RESC[i] && !COND[i])) && [[ ${KIND[r]} != read' $'if ((r >= 0 && !RESC[i] && !COND[i] && !PIPE[i] && !EACH[i])) && [[ ${KIND[r]} != read' ;;
    i245_mark_after_eq) swap_all "$f" '|${B5}|${B6})' '|${B6})' ;;
    i245_typo_to_bash) swap_all "$f" '|${B5}|${B6})' '|${B5})' ;;
    i245_mark_unread) swap "$f" $'want \'=\'\n  parse_marks\n' $'want \'=\'\n' ;;
    i245_tail_unnamed) swap "$f" 'parse_trailing_mark "${LINE:POS}"' 'parse_trailing_input "${LINE:POS}"' ;;
    i244_err_newline) swap "$f" 'if [[ $e == *"$shown"* ]]; then e=$(cat -- "$P.err"; printf x); e=${e%x}; printf '"'"'%s'"'"'' 'if :; then printf '"'"'%s\n'"'"'' ;;
    rv_no_script) swap "$f" $'printf \'%s\' "$SCRIPT_TEXT" >"$W/.script"' $': >"$W/.script"' ;;
    rv_fresh_run) swap "$f" $'[[ -n $AGAIN_FROM ]] || AGAIN_FROM=$RESUME_FROM' ':' ;;
    rv_in_lost) swap "$f" $'[[ -n $SVAR_IN || ! -s $RESUME_FROM/.in ]] || SVAR_IN=$(<"$RESUME_FROM/.in")' ':' ;;
    rv_cwd_lost) swap "$f" $'cd -- "$rcwd" 2>/dev/null || fail2_msg 0 rt_resume_cwd "$rcwd"' ':' ;;
    rv_args_lost) swap "$f" $'if ((${#SARGS[@]} == 0)) && [[ -s $RESUME_FROM/.args ]]; then mapfile -d \'\' -t SARGS <"$RESUME_FROM/.args"; fi' ':' ;;
    rv_with_ignored) swap "$f" $'[[ -n ${RB[$nm]+x} ]] && AT[${RB[$nm]}]=$nm' ':' ;;
    rv_with_marks_left) swap "$f" $'SRCB[i]=$LNO   # 0.25.0' $'SRCB[i]=${STMT_LNO:-$LNO}   # 0.25.0' ;;
    rv_with_body_left) swap "$f" $'IDX[$nm]=$i SRCE[i]=$SRCI' $'IDX[$nm]=$i SRCE[i]=${SRCL[i]}' ;;
    rv_with_bash_ok) swap "$f" $'((OUTLINE && l0 > OUTLINE_BASE)) && fail2_msg "$l0" parse_with_bare' ':' ;;
    rv_with_seam_open) swap "$f" $'((OUTLINE && LNO == OUTLINE_BASE + 1)) && flush_bare' ':' ;;
    rv_with_twice_ok) swap "$f" $'((OUTLINE && LNO > OUTLINE_BASE && SRCB[dup] <= OUTLINE_BASE && !ISBASH[dup]))' $'((OUTLINE && LNO > OUTLINE_BASE && !ISBASH[dup]))' ;;
    rv_with_plain_ok) swap "$f" $'[[ $b == plain ]] && fail2_msg 0 rt_with_plain' ':' ;;
    rv_line_from_cat) swap "$f" $'if ((OUTLINE && ln > OUTLINE_BASE)); then ln=' $'if false; then ln=' ;;
    rv_with_must_run) swap "$f" $'[[ -n ${WITHN[${NAME[i]}]+x} ]] && return 0' ':' ;;
    rv_stopped_silent) swap "$f" $'((REPLIED || SUBDEPTH || RAW)) || stopped_reply' ':' ;;
    rv_stopped_noise) swap "$f" $'[[ -f $AGAIN_FROM/$j.state ]] || return 0' ':' ;;
    rv_stopped_no_voices) swap "$f" '[[ -s $W/$i.state && -z ${TX[i]-} ]] && emit "$i" 2>/dev/null' ':' ;;
    rv_stopped_tx_voice) swap "$f" '[[ -s $W/$i.state && -z ${TX[i]-} ]] && emit' '[[ -s $W/$i.state ]] && emit' ;;
    rv_stopped_no_running) swap "$f" 'jset n "$NS${NAME[i]}"; rj+="$n,"' 'jset n "$NS${NAME[i]}"' ;;
    rv_stopped_twice) swap "$f" $'  EMITTED[$1]=1\n' '' ;;
    *) echo "知らない壊し方: $1"; return 1 ;;
  esac || { echo "壊せなかった（置き換えが当たらない）: $1"; return 1; }
  cmp -s "$HERE/bin/svar" "$f" && { echo "壊せなかった（置き換えが当たらない）: $1"; return 1; }
  bash -n "$f" || { echo "壊した写しが構文で落ちる（試しにならない）: $1"; return 1; }
  return 0
}
ALL='rv_no_script rv_fresh_run rv_in_lost rv_cwd_lost rv_args_lost rv_with_ignored rv_with_marks_left rv_with_body_left rv_with_bash_ok rv_with_seam_open rv_with_twice_ok rv_with_plain_ok rv_line_from_cat rv_with_must_run rv_stopped_silent rv_stopped_noise rv_stopped_no_voices rv_stopped_tx_voice rv_stopped_no_running rv_stopped_twice i246_watch_off i246_leftover_dark i246_match_any i246_never_settle i246_hidden_seen i246_underscore i246_xtrace i246_path_short i246_sudo_answer i246_fix_dot_only term_leaves_lines fix_default_off fix_default_on fix_ignore_env fix_auto_plan fix_auto_clean fix_ignore_noauto fix_runs_preview fix_auto_guard fix_reports_no_rule read_unbounded one_shot_original pure_reuse timeout_no_kill notice_loud no_parallel wsl_argv sh_argv no_expect no_verify no_guard space_class timeout_ok no_len no_split no_edge no_sha no_argv_sha no_stray no_native no_hop block_interp block_trim no_pipe no_strict no_reason no_empty no_pure no_open no_cont no_barrier no_pad no_args actor_any no_in write_corrupt write_blind path_raw again_all again_resend again_chunk again_write each_noenv each_zero_ok each_nocap no_crlf cr_all clip_head clip_units utf8_raw serve_nostop serve_blind again_tpl arr_copy no_link wpath_c missing_translation_fallback serve_norecheck serve_probe_late serve_orphan serve_noguard serve_nokill serve_died_ok pure_copy pure_rel wave_wall no_deps chunk_early after_chunk_early brief_all brief_hide_out brief_hide_failed brief_order_counts brief_state_counts brief_emit_early brief_keep_allow brief_full_not_ok brief_no_actor brief_items_full brief_wrote_full brief_cwd_always brief_no_work brief_no_full literal_off literal_any_name again_upstream again_upstream_wait again_upstream_skip again_stale_rc reply_noisy serve_probe_silent again_upstream_write reply_stale_cause expand_no_ns expand_no_voices expand_no_merge expand_no_check expand_check_lang expand_no_records expand_trust_exit expand_unknown_ok expand_empty_ok expand_no_depth expand_no_max expand_retry_fresh expand_resume_fresh expand_no_stale expand_child_stale_off expand_timeout_err expand_as_bash expand_no_reply_out locale_lost hello_no_tty hello_no_sudo hello_child_ok hello_reason_always hello_again_always hello_plan_flag hello_up_no_check hello_up_retro hello_up_twice hello_up_child_ok hello_up_heredoc actor_late_ok sub_human_alone sub_human_all_lines hello_up_rename hello_up_no_record anno_drop anno_nonstmt anno_eof anno_known_only anno_line_stmt anno_any_at hold_ignored hold_take_none hold_alone_ignored hold_alone_late rescue_unknown_ok rescue_counts_failed rescue_always rescue_reads_out tx_no_stage tx_commit_on_fail tx_no_wait tx_emit_early tx_rollback_keep_out tx_serve_ok staged_any graph_no_op expand_rescued_lost tx_expect_skip tx_commit_unheld resv_ignored piped_as_done pipe_left_off pipe_left_sigpipe pipe_left_env_leak pipe_left_user_env pipe_left_shape_newline pipe_left_observed_any after_ignored after_stale_all undo_as_rescue undo_any_line tx_up_commit tx_up_drop said_off native_noconv lang_flag_ignored hold_name_unset hold_alone_overtaken hold_alone_need_none wait_cycle_off block_graph_last block_plan_none barrier_plan_hidden child_hold_unlifted esc_reject_unknown esc_drop_backslash esc_form_feed esc_slash esc_u_strict esc_no_newline nul_ignored read_pipe_twice fix_pipe_off pipe_known_auto_only pipe_known_shadow pipe_trap_names fix_pipe_answers fix_pipe_partial fix_pipe_closes fix_pipe_guess fix_pipe_dyn fix_pipe_bp fix_pipe_ok_note law_rescue_chain law_rescue_order law_rescue_inside law_inside_unknown law_inside_unknown_deep law_spaced_op law_pipe_quote law_pipe_heredoc law_pipe_compound pl_argv pl_suffix_lost pl_alias_lost pl_override_ignored pl_first_args pl_pwsh_no_bom pl_php_no_tag pl_cmd_no_wrap pl_missing_ok pl_comment_sign pl_strict_any empty_option_ok empty_c_option_ok missing_value_loops empty_pattern_ok bom_kept bom_pure_orig underscore_lost underscore_user_lost underscore_trap_dropped i243_write_judge i243_epipe_any i243_epipe_rust i243_judge_expect i243_judge_reject i243_same_file_rc i243_uncompared_rerun i243_no_need_tools i243_fail2_extra i243_skipw_off i243_skipw_upstream i243_anno_after i243_anno_undo i244_read_dash i244_err_newline i245_mark_after_eq i245_typo_to_bash i245_mark_unread i245_tail_unnamed'
# Every documented mutation must participate in a full run.
for k in "${!WHY[@]}"; do
  [[ " $ALL " == *" $k "* ]] || { printf 'Mutation missing from ALL: %s\n' "$k" >&2; exit 1; }
done
red=0 green=0 miss=0 skip=0 MISSED=() GREEN=() SKIPPED=()
# この機体では緑が正しい壊し方（赤にならない線）。全部の柵を走らせても緑が出るだけなので、
# 壊せるか（置き換えが当たるか）だけを確かめて、柵は走らせない。SVAR_MUT_CONFIRM_GREEN=1 で走らせる。
green_here() {
  # 端末のある root の柵でだけ赤になる壊し方（root でない機体では緑が正しい）/ red only under the root terminal checks
  if ((EUID != 0)); then case $1 in sub_human_all_lines|hello_up_rename|hello_up_no_record) return 0 ;; esac; fi
  case "${OSTYPE:-}:$1" in
    msys*:no_link|cygwin*:no_link|msys*:hello_no_sudo|cygwin*:hello_no_sudo) return 0 ;;
    # 0.24.3: PATH から道具を一つだけ外す柵は Windows では組めない（msys の DLL ごと写さないと bash が起きない）
    msys*:i243_no_need_tools|cygwin*:i243_no_need_tools|msys*:i243_fail2_extra|cygwin*:i243_fail2_extra) return 0 ;;
    # notice_loud: WSL の timeout は KILL で自分ごと落ちないので、知らせはもともと出ない（緑が正しい）
    linux*:wsl_argv|linux*:notice_loud|linux*:native_noconv|linux*:space_class|linux*:no_edge|linux*:no_native|linux*:no_hop|linux*:path_raw|linux*:clip_units|linux*:arr_copy|linux*:wpath_c|linux*:pl_cmd_no_wrap) return 0 ;;
  esac
  return 1
}
printf 'Mutation evidence: %s\n' "$M"

# Try the relevant original regression first. A passing selection proves nothing
# about survival: run the normal suite whenever the selection does not kill.
# Each section is also run on the unmodified executable before accepting kills.
focus_section() {
  unit=test tag=
  case $1 in
    term_leaves_lines) tag=term181_stops_lines ;;
    one_shot_original|read_pipe_twice|pure_reuse|read_unbounded|timeout_no_kill|serve_probe_late) unit=l6-review ;;
    hello_*|sub_human_*|actor_late_ok) unit=hello ;;
    fix_pipe_*|pipe_known_*|pipe_trap_names) unit=fix ;;
    esc_*|nul_ignored) tag=ascii_strings ;;
    sh_argv|no_strict) tag=strict_pipefail ;;
    wsl_argv) tag=wsl_len40000 ;;
    no_deps) tag=truncation_full_passed ;;
    clip_head) tag=lang_en_clip ;;
    space_class) tag=example_rc ;;
    no_expect|no_verify|no_guard|no_parallel|timeout_ok|notice_loud|anno_*) tag=expect_mismatch_err ;;
    no_len|no_split|no_sha) tag=c_runs ;;
    no_argv_sha|no_stray) tag=argv_sha_refuses ;;
    no_native|no_hop|no_edge) tag=c_edge_refuses ;;
    block_interp|block_trim) tag=block_verbatim ;;
    no_pipe) tag=pipe_stdin ;;
    no_reason|no_empty) tag=reason_too_short ;;
    no_pure|no_open|no_cont|no_barrier|no_pad|no_args|actor_any) tag=bash_pure_script ;;
    no_in) tag=in_relative_to_in ;;
    write_corrupt|write_blind) tag=write_verbatim ;;
    path_raw) tag=path_py ;;
    again_tpl|arr_copy|no_link|wpath_c|clip_units|utf8_raw) tag=script_arg_may_look_like_option ;;
    empty_option_ok|empty_c_option_ok|missing_value_loops|empty_pattern_ok) tag=empty_values_first ;;
    bom_*) tag=bom_first ;;
    underscore_*) tag=underscore_start ;;
    again_*|reply_stale_cause) tag=again_reuses_ok ;;
    each_*) tag=each_env ;;
    no_crlf|cr_all) tag=s_crlf_normalized ;;
    serve_nostop|serve_blind|serve_probe_silent) tag=serve_stopped_at_end ;;
    serve_norecheck|serve_noguard|serve_nokill|serve_died_ok) tag=serve_dead_during_check ;;
    pure_copy|pure_rel) tag=pure_runs_from_its_path ;;
    wave_wall|chunk_early|after_chunk_early) tag=wave_no_wall ;;
    brief_*) tag=brief_one_line ;;
    literal_*) tag=literal_ref_run ;;
    reply_noisy) tag=reply_noisy_named ;;
    locale_lost) tag=locale_child_set; unit=expand ;;
    expand_rescued_lost) tag=expand_rescued; unit=compose ;;
    expand_no_ns|expand_no_voices|expand_no_merge|expand_no_reply_out|expand_as_bash) unit=expand; tag=expand_pipe_lines ;;
    expand_no_check|expand_check_lang) unit=expand; tag=expand_static_refused ;;
    expand_no_records) unit=expand; tag=expand_dynamic_refused ;;
    expand_trust_exit|expand_unknown_ok) unit=expand; tag=expand_failed ;;
    expand_empty_ok) unit=expand; tag=expand_empty ;;
    expand_no_depth|expand_no_max) unit=expand; tag=expand_depth ;;
    expand_retry_fresh|expand_resume_fresh|expand_no_stale|expand_child_stale_off) unit=expand; tag=expand_retry ;;
    expand_timeout_err) unit=expand ;; # the timeout section reuses x_pipe.svar
    after_*|undo_*|said_off|tx_up_*|native_noconv|lang_flag_ignored) tag=after18_waits ;;
    hold_name_unset|hold_alone_overtaken|hold_alone_need_none|wait_cycle_off|block_graph_last|block_plan_none|barrier_plan_hidden|child_hold_unlifted)
      unit=compose; tag=hold_odd_name ;;
    hold_*) unit=compose; tag=hold_serial ;;
    rescue_*) unit=compose; tag=rescue_runs ;;
    tx_expect_skip) unit=compose; tag=tx_expect_checked ;;
    tx_commit_unheld|resv_ignored) unit=compose; tag=tx_hold_covers_commit ;;
    tx_*|staged_any) unit=compose; tag=tx_commit ;;
    graph_no_op) unit=compose ;; # graph assertions reuse the rescue/tx/hold fixtures
    piped_as_done|pipe_left_shape_newline|pipe_left_observed_any) unit=compose; tag=reply_piped_named ;;
    pipe_left_*) unit=compose; tag=pipe_left_unknown ;;
    missing_translation_fallback) tag=lang_no_fallback ;;
    i243_*) tag=i243_write_check_first ;;
    rv_stopped_*) tag=stopped_returns_work ;;
    rv_*) tag=resume_from_work ;;
    i246_*) tag=i246_mid ;;
    i245_*) tag=i245_typo ;;
    i244_*) tag=i244_read_dash ;;
    *) return 1 ;;
  esac
}

write_selection() {
  local target=$1 src=$HERE/tests/$unit.sh
  if [[ $unit == fix ]]; then
    printf 'exec bash "%s"\n' "$src" >"$target"
    return
  fi
  # Use the canonical functions, fixtures and assertions, with the same $0 as test.sh.
  sed '/^OUT=/,$d' "$HERE/tests/test.sh" >"$target" || return 1
  sed -n '/^work_of() /p; /^CR=/p; /^long2=/p' "$HERE/tests/test.sh" >>"$target"
  echo 'mkdir -p "$T/site/d1" "$T/site/w" "$T/agb"' >>"$target"
  if [[ -z $tag ]]; then
    printf 'source "%s"\n' "$src" >>"$target"
  else
    if [[ $unit != test ]]; then sed '/^# --- /,$d' "$src" >>"$target"; fi
    # Select a complete top-level section by an assertion in it. Never count
    # a missing/moved marker as a passing test. Strip the final suite summary.
    awk -v tag="$tag" '
      /^# --- / || /^cat >"\$T\/english.svar"/ || /^source "\$HERE\/tests\// || /^printf .*通過 \/ %s/ {
        if (found) { print block; emitted=1; exit }; block=""
      }
      {block=block $0 "\n"; if ($1=="ok" && $2==tag) found=1}
      END {if (found && !emitted) print block; if (!found) exit 1}
    ' "$src" >>"$target" || return 1
  fi
  cat >>"$target" <<'SH'
if ((FAIL)); then printf '落ちた: %s\n' "${FAILED[*]}"; exit 1; fi
((PASS)) || exit 2
SH
  bash -n "$target"
}

declare -A usable
run_selection() {
  local bin=$1 script=$2 output=$3 fast=1
  # Allow the TERM regression to clean up the surviving child after an assertion failure.
  [[ $tag == term181_stops_lines ]] && fast=0
  SVAR_FAIL_FAST=$fast SVAR="$bin" timeout "${SVAR_MUT_TIMEOUT:-240}" \
    bash -c 'source "$1"' "$HERE/tests/test.sh" "$script" >"$output" 2>&1
}

suite_of() { # その壊し方を見張る柵
  local s=${SVAR_MUT_SUITE:-$HERE/tests/test.sh}
  [[ $1 == serve_orphan ]] && s=$HERE/tests/service-cleanup.sh
  [[ $1 == fix_* ]] && s=$HERE/tests/fix.sh
  [[ $1 == law_* ]] && s=$HERE/tests/laws.sh
  [[ $1 == pl_* ]] && s=$HERE/tests/langs.sh
  printf '%s' "$s"
}

# 対象節を先に走らせる壊し方なら「節の名 unit tag」を出す。走らせない壊し方なら 1。
section_of() {
  local suite; suite=$(suite_of "$1")
  [[ $suite == "$HERE/tests/test.sh" && -z ${SVAR_MUT_SUITE:-} && ${SVAR_MUT_FOCUS:-1} == 1 ]] || return 1
  focus_section "$1" || return 1
  printf '%s %s %s\n' "$unit-${tag:-all}" "$unit" "$tag"
}

# 節を壊す前の本物で走らせ、緑なら使う（$M/usable-<節> に 1 か 0）。節ごとに一度だけ。
check_section() {
  local key=$1; unit=$2 tag=$3
  if write_selection "$M/section-$key.sh" && run_selection "$HERE/bin/svar" "$M/section-$key.sh" "$M/base-$key.log"; then
    printf 1 >"$M/usable-$key"
  else
    printf 0 >"$M/usable-$key"
  fi
}

# 一つの壊し方を走らせ、結果を $M/<名>.res に三行で書く（種類・中身・書き添え）。
# 書くのは自分の名前の物だけなので、並べて走らせても互いの物を読まない。
one() {
  local k=$1 log suite rc=2 key line note=
  if ! mut "$k"; then printf 'nomut\n\n\n' >"$M/$k.res"; return; fi
  if [[ ${SVAR_MUT_CONFIRM_GREEN:-0} != 1 ]] && green_here "$k"; then printf 'skip\n\n\n' >"$M/$k.res"; return; fi
  log=$M/$k.log
  suite=$(suite_of "$k")
  if line=$(section_of "$k"); then
    read -r key unit tag <<<"$line"
    [[ -f $M/usable-$key ]] || check_section "$key" "$unit" "$tag"
    if [[ $(<"$M/usable-$key") == 1 ]]; then run_selection "$M/$k" "$M/section-$key.sh" "$log"; rc=$?; fi
  fi
  if ! { ((rc == 1)) && grep -q '^落ちた:' "$log"; }; then
    if [[ -e $log ]]; then
      mv "$log" "$M/$k.focus.log"
      note="Full suite $k (${suite##*/})"
    fi
    SVAR_FAIL_FAST=1 SVAR=$M/$k timeout "${SVAR_MUT_TIMEOUT:-1800}" bash "$suite" >"$log" 2>&1; rc=$?
  fi
  if ((rc == 1)) && grep -q '^落ちた:' "$log"; then
    printf 'red\n%s\n%s\n' "$(grep -m1 '^落ちた:' "$log")" "$note" >"$M/$k.res"
  elif ((rc == 0)); then
    printf 'green\n\n%s\n' "$note" >"$M/$k.res"
  else
    printf 'miss\nexit=%s log=%s\n%s\n' "$rc" "$log" "$note" >"$M/$k.res"
  fi
}

read -r -a LIST <<<"${SVAR_MUT:-$ALL}"
JOBS=${SVAR_MUT_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 1)}
[[ $JOBS =~ ^[1-9][0-9]*$ ]] || { printf 'SVAR_MUT_JOBS must be a positive integer: %s\n' "$JOBS" >&2; exit 2; }
printf 'Jobs: %s\n' "$JOBS"
throttle() { while (($(jobs -rp | wc -l) >= JOBS)); do wait -n; done; }
if ((JOBS > 1)); then
  # 節を使わない壊し方（fix・laws・langs などの柵を丸ごと回す長い物）を先に起こす。長い物を後ろに残すと、
  # 最後に数本だけが走る時間が延びる。節を使う物は、節を全部確かめてから並べる（同じ節を二つの手が同時に書かない）。
  # Long mutations (whole suites, no section) start first; the sectioned ones wait only for the section checks.
  # 時間を測る柵に頼る壊し方は、並べた負荷で揺れる（十二本の中では term181 の節が壊す前の本物でも通らなかった）。
  # 並べた物が全部終わってから、一本ずつ走らせる（svar の @hold(*) と同じ考え）。
  # Mutations whose fences measure time run alone, after the parallel ones (as @hold(*) does in svar).
  ALONE=" term_leaves_lines timeout_no_kill after_chunk_early expand_timeout_err "
  declare -A seen
  LATER=() SPIDS=() LAST=()
  for k in "${LIST[@]}"; do
    if [[ $ALONE == *" $k "* ]]; then LAST+=("$k")
    elif line=$(section_of "$k"); then LATER+=("$k")
    else throttle; one "$k" &
    fi
  done
  for k in "${LATER[@]}"; do
    [[ ${SVAR_MUT_CONFIRM_GREEN:-0} != 1 ]] && green_here "$k" && continue
    read -r key u t <<<"$(section_of "$k")"
    [[ -n ${seen[$key]+x} ]] && continue
    seen[$key]=1
    throttle; check_section "$key" "$u" "$t" & SPIDS+=($!)
  done
  ((${#SPIDS[@]})) && wait "${SPIDS[@]}"
  for k in "${LATER[@]}"; do throttle; one "$k" & done
  wait
  for k in "${LAST[@]}"; do
    # 負荷の中で確かめて通らなかった節は、一本の時にもう一度確かめる / recheck a section that failed under load
    if line=$(section_of "$k"); then
      read -r key _ <<<"$line"
      [[ $(cat "$M/usable-$key" 2>/dev/null) == 1 ]] || rm -f "$M/usable-$key"
    fi
    one "$k"
  done
else
  for k in "${LIST[@]}"; do one "$k"; done
fi

# 結果は書いた順（一覧の順）に読む。並べても出る文の順は変わらない。
for k in "${LIST[@]}"; do
  kind=lost what= note=
  if [[ -f $M/$k.res ]]; then { IFS= read -r kind; IFS= read -r what; IFS= read -r note; } <"$M/$k.res"; fi
  [[ -n $note ]] && printf '%s\n' "$note"
  case $kind in
    red) ((red++)); printf '赤 %s — %s\n' "$k" "$what" ;;
    green) ((green++)); GREEN+=("$k"); printf '緑 %s\n' "$k" ;;
    skip) ((skip++)); SKIPPED+=("$k"); printf '飛ばした %s（この機体では緑が正しい）\n' "$k" ;;
    nomut) ((miss++)); MISSED+=("$k") ;;
    *) ((miss++)); MISSED+=("$k"); printf '検査不成立 %s %s\n' "$k" "${what:-result=$kind}" ;;
  esac
done
printf '\n壊した %s 通りのうち 赤 %s / 緑 %s / 壊せなかった %s（%s）\n' "$((red + green + miss))" "$red" "$green" "$miss" "$(bash --version | head -1)"
((green)) && printf '緑: %s\n' "${GREEN[*]}"
((skip)) && printf '飛ばした %s（この機体では緑が正しいので柵を走らせていない）: %s\n' "$skip" "${SKIPPED[*]}"
unexpected=0
for k in "${GREEN[@]}"; do
  green_here "$k" || { printf 'UNEXPECTED SURVIVOR %s\n' "$k"; unexpected=1; }
done
((unexpected == 0)) || exit 1
((miss == 0)) || { printf '壊せなかった: %s\n' "${MISSED[*]}"; exit 1; }

exit 0
