"""洗い出しの突き合わせ。引数: 置き場（index.json・res_win・res_lin）。
C1 Windows と WSL が同じ / C2 印の置き場所だけが違う組は、文と同じ行（same）と同じ結果
C3 走らせない記術は終了 2 で一行も走らない / C4 bash の誤りが漏れない / C5 bash のヒアドキュメントの中の印の形は bash の字のまま
"""
import json, sys, pathlib, collections
root = pathlib.Path(sys.argv[1])
idx = json.loads((root / "index.json").read_text(encoding="utf-8"))

def norm(plat, cid, drop_line=False):
    d = root / f"res_{plat}"
    rc = (d / f"{cid}.rc").read_text().strip()
    rows = []
    raw = (d / f"{cid}.out").read_text(encoding="utf-8", errors="replace")
    for ln in raw.splitlines():
        try:
            j = json.loads(ln)
        except Exception:
            rows.append(("text", ln[:200]))
            continue
        if "name" in j:
            rows.append(("line", None if drop_line else j.get("line"), j["name"], j.get("state"), j.get("code"), (j.get("out") or "")[:200]))
        elif "reply" in j:
            rows.append(("summary", j.get("summary", {}).get("state")))
        elif "state" in j:
            rows.append(("err", None if drop_line else j.get("line"), j.get("note")))
    rows.sort(key=lambda r: json.dumps(r, ensure_ascii=False))
    return rc, rows, raw

bad = collections.defaultdict(list)
for c in idx:
    cid = c["id"]
    have = [p for p in ("win", "lin") if (root / f"res_{p}").is_dir()]
    w = norm(have[0], cid); l = norm(have[-1], cid)
    if len(have) == 2 and (w[0], w[1]) != (l[0], l[1]):
        bad["C1 Windows と WSL が違う"].append((cid, c["group"], c["place"], w[0], l[0]))
    for plat, r in ((have[0], w), (have[-1], l))[:len(have)]:
        rc, rows, raw = r
        if c["expect"] == "refuse":
            ran = [x for x in rows if x[0] == "line"]
            if rc != "2" or ran:
                bad[f"C3 止まるはずが走った（{plat}）"].append((cid, c["group"], rc))
        elif c["group"].startswith("ok|") and rc != "0":
            bad[f"C6 正しい bash の行が走らなかった（{plat}）"].append((cid, c["group"], rc, [x for x in rows if x[0] == "err"]))
        elif rc == "2":
            bad[f"C3' 走るはずが止まった（{plat}・中身を見る）"].append((cid, c["group"], c["place"], [x for x in rows if x[0] == "err"]))
        if "command not found" in raw or "syntax error" in raw:
            bad[f"C4 bash の誤りが漏れた（{plat}）"].append((cid, c["group"], c["place"]))
        if "|heredoc" in c["group"] and rc != "2":
            outs = [x[5] for x in rows if x[0] == "line" and str(x[2]).startswith("bash:")]
            if not any("@timeout(1)" in o and "inside" in o for o in outs):
                bad[f"C5 ヒアドキュメントの中身が bash の字でない（{plat}）"].append((cid, c["group"], c["place"]))

groups = collections.defaultdict(dict)
for c in idx:
    if c["group"].startswith("bad|"):
        continue
    groups[c["group"]][c["place"]] = c["id"]
for g, places in groups.items():
    if "same" not in places:
        continue
    for plat in [p for p in ("win", "lin") if (root / f"res_{p}").is_dir()]:
        base = norm(plat, places["same"], drop_line=True)
        for pl, cid in places.items():
            if pl == "same":
                continue
            other = norm(plat, cid, drop_line=True)
            if (base[0], base[1]) != (other[0], other[1]):
                bad[f"C2 印の置き場所で結果が変わる（{plat}）"].append((g, pl, base[0], other[0]))

total = len(idx)
print(f"記術 {total} 通り × 2 機体・組 {len(groups)}")
if not bad:
    print("食い違い 0・崩れ 0")
for k, v in bad.items():
    print(f"== {k}: {len(v)} 件")
    for x in v[:8]:
        print("   ", json.dumps(x, ensure_ascii=False)[:300])
sys.exit(1 if any(not k.startswith("C3'") for k in bad) else 0)
