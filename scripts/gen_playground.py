#!/usr/bin/env python3
"""Regenerate docs/playground.html: inline the js-backend moonrv engine plus a
small native-JS UI and a few sample ELFs into one self-contained page.

Prereq:  moon build playground --target js
Run:     python3 scripts/gen_playground.py
"""
import os, json

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TD = os.path.join(ROOT, "testdata")
ENGINE = os.path.join(ROOT, "_build", "js", "debug", "build", "playground", "playground.js")

EXIT42 = "7f454c460101010000000000000000000200f300010000005400010034000000c00100000000000034002000010028000600050001000000000000000000010000000100600000006000000005000000001000001305a0029308d00573000000412300000072697363760001190000000572763332693270305f6d3270305f61327030000000000000000000000000000000000000000000540001000000000003000100000000000000000000000000030002000100000060180100000000001000f1ff1300000060100100000000001000010034000000540001000000000010000100230000006010010000000000100001002f0000006010010000000000100001003b0000006010010000000000100001004a00000060100100000000001000010051000000601001000000000010000100005f5f676c6f62616c5f706f696e74657224005f5f53444154415f424547494e5f5f005f5f4253535f454e445f5f005f5f6273735f7374617274005f5f444154415f424547494e5f5f005f6564617461005f656e6400002e73796d746162002e737472746162002e7368737472746162002e74657874002e72697363762e617474726962757465730000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001b000000010000000600000054000100540000000c00000000000000000000000400000000000000210000000300007000000000000000006000000024000000000000000000000001000000000000000100000002000000000000000000000084000000b00000000400000003000000040000001000000009000000030000000000000000000000340100005600000000000000000000000100000000000000110000000300000000000000000000008a0100003300000000000000000000000100000000000000"

def main():
    engine = open(ENGINE, encoding="utf-8").read()
    samples = [("exit(42) 最小汇编", EXIT42)]
    for label, fn in [("hello 世界", "hello-rv32"), ("fib(20)=6765", "fib-rv32"),
                      ("素数筛 <8192", "sieve-rv32"), ("4x4 矩阵乘法", "matmul-rv32")]:
        p = os.path.join(TD, fn)
        if os.path.exists(p):
            samples.append((label, open(p, "rb").read().hex()))
    samples_js = "const SAMPLES = " + json.dumps(dict(samples), ensure_ascii=False) + ";\n"
    options = "".join('<option value="%s">%s</option>' % (k, k) for k, _ in samples)
    helper = "globalThis.__pgRun = function(mode, hex){ return globalThis.moonrv_dispatch(mode + String(hex).replace(/\\s+/g, '')); };\n"
    app = """
const hexEl = document.getElementById('hex');
const outEl = document.getElementById('out');
const selEl = document.getElementById('sample');
function loadSample(){ hexEl.value = SAMPLES[selEl.value] || ''; outEl.textContent = ''; }
function go(mode){
  const hex = hexEl.value;
  if(!hex.replace(/\\s+/g,'')){ outEl.textContent = '请先选择样例或粘贴 ELF 的 hex。'; return; }
  try { outEl.textContent = globalThis.__pgRun(mode, hex); }
  catch(e){ outEl.textContent = 'ERR: ' + e; }
}
document.getElementById('run').onclick = function(){ go('r'); };
document.getElementById('trace').onclick = function(){ go('t'); };
document.getElementById('disasm').onclick = function(){ go('d'); };
selEl.onchange = loadSample;
loadSample();
"""
    css = """
:root{--bg:#0f1420;--panel:#171e2e;--ink:#e6ebf5;--mut:#8b96ad;--acc:#5b9dff;--line:#26304a;}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font-family:system-ui,-apple-system,'Segoe UI',Roboto,'Noto Sans SC',sans-serif;line-height:1.5}
header{position:sticky;top:0;background:var(--panel);border-bottom:1px solid var(--line);padding:14px 20px}
header h1{margin:0;font-size:18px}
header p{margin:4px 0 0;color:var(--mut);font-size:13px}
main{max-width:960px;margin:0 auto;padding:20px}
.row{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:12px}
select,button{background:var(--panel);color:var(--ink);border:1px solid var(--line);border-radius:8px;padding:8px 12px;font-size:14px}
button{cursor:pointer}
button:hover{border-color:var(--acc)}
button.primary{background:var(--acc);border-color:var(--acc);color:#08111f;font-weight:600}
textarea{width:100%;height:120px;background:var(--panel);color:var(--ink);border:1px solid var(--line);border-radius:8px;padding:10px;font-family:ui-monospace,Consolas,monospace;font-size:12px;resize:vertical}
pre{background:var(--panel);border:1px solid var(--line);border-radius:8px;padding:14px;min-height:160px;overflow:auto;font-family:ui-monospace,Consolas,monospace;font-size:13px;white-space:pre-wrap}
label{color:var(--mut);font-size:13px}
.hint{color:var(--mut);font-size:12px;margin-top:8px}
"""
    html = """<!DOCTYPE html>
<html lang="zh">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>moonrv · RISC-V 浏览器 playground</title>
<style>__CSS__</style>
</head>
<body>
<header>
  <h1><span>moonrv · RISC-V 浏览器 playground</span></h1>
  <p><span>纯 MoonBit 引擎编译为 JavaScript，在浏览器内执行 RV32IMAC / RV64IMAC 用户态 ELF。无需服务器。</span></p>
</header>
<main>
  <div class="row">
    <label for="sample"><span>样例</span></label>
    <select id="sample">__OPTIONS__</select>
    <button id="run" class="primary"><span>运行</span></button>
    <button id="trace"><span>单步 trace</span></button>
    <button id="disasm"><span>反汇编</span></button>
  </div>
  <label for="hex"><span>ELF 十六进制（可粘贴自定义静态 RISC-V ELF）</span></label>
  <textarea id="hex" spellcheck="false"></textarea>
  <div class="hint"><span>运行 = exit/steps/stdout；trace = 逐指令（RV32，最多 60 步）；反汇编 = 入口起 30 字。</span></div>
  <pre id="out"></pre>
</main>
<script>
__ENGINE__
</script>
<script>
__SAMPLES__
</script>
<script>
__HELPER__
</script>
<script>
__APP__
</script>
</body>
</html>
"""
    html = html.replace("__CSS__", css).replace("__OPTIONS__", options)
    html = html.replace("__ENGINE__", engine).replace("__SAMPLES__", samples_js)
    html = html.replace("__HELPER__", helper).replace("__APP__", app)
    out = os.path.join(ROOT, "docs", "playground.html")
    open(out, "w", encoding="utf-8").write(html)
    print("wrote", out, len(html), "bytes;", len(samples), "samples")

if __name__ == "__main__":
    main()