#!/usr/bin/env python3
"""Ve waveform tu soc.vcd: (1) giao dich APB zero-wait (ghi GPIO), (2) stall dai do UART ban."""
import sys, matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt

WANT = {'tb_soc.clk':'clk','tb_soc.dut.u_cpu.pc_out':'PC','tb_soc.dut.stall':'stall',
        'tb_soc.dut.apb_req':'apb_req','tb_soc.dut.PSEL':'PSEL','tb_soc.dut.PENABLE':'PENABLE',
        'tb_soc.dut.PWRITE':'PWRITE','tb_soc.dut.PREADY':'PREADY','tb_soc.uart_tx':'uart_tx'}
def parse(fn):
    scope, ids, sig = [], {}, {k:[] for k in WANT.values()}
    for ln in open(fn):
        t = ln.split()
        if not t: continue
        if t[0]=='$scope': scope.append(t[2])
        elif t[0]=='$upscope': scope.pop()
        elif t[0]=='$var':
            name = '.'.join(scope+[t[4]])
            if name in WANT: ids.setdefault(t[3], []).append(WANT[name])
        elif t[0]=='$enddefinitions': break
    now = 0; started = False
    for ln in open(fn):
        ln = ln.strip()
        if not started:
            started = ln.startswith('$enddefinitions'); continue
        if not ln: continue
        if ln[0]=='#': now = int(ln[1:]); continue
        if ln[0]=='b':
            parts = ln[1:].split()
            if len(parts) != 2: continue          # bo qua tham so kieu chuoi
            v, i = parts; val = int(v,2) if set(v)<= set('01') else None
        elif ln[0] in '01xzXZ': val, i = (int(ln[0]) if ln[0] in '01' else None), ln[1:]
        else: continue
        for nm in ids.get(i, []): sig[nm].append((now, val))
    return sig
def val_at(tr, t):
    v = None
    for ts, x in tr:
        if ts > t: break
        v = x
    return v
def draw(sig, t0, t1, title, fn):
    names = ['clk','PC','stall','apb_req','PSEL','PENABLE','PWRITE','PREADY']
    fig, axs = plt.subplots(len(names), 1, figsize=(12, 7), sharex=True)
    for ax, nm in zip(axs, names):
        tr = [(t,v) for t,v in sig[nm]]
        if nm == 'PC':
            pts = [(t0, val_at(tr,t0))] + [(t,v) for t,v in tr if t0 < t <= t1]
            for k,(t,v) in enumerate(pts):
                e = pts[k+1][0] if k+1 < len(pts) else t1
                ax.axvspan(t/1000, e/1000, ymin=.1, ymax=.9, fc='#dde8f5', ec='#4a78b0')
                ax.text((t+e)/2000, .5, f"{v & 0xFFFF:04x}" if v is not None else 'x', ha='center', va='center', fontsize=7)
            ax.set_yticks([])
        else:
            xs, ys = [t0/1000], [val_at(tr,t0) or 0]
            for t,v in tr:
                if t0 < t <= t1: xs += [t/1000, t/1000]; ys += [ys[-1], v or 0]
            xs.append(t1/1000); ys.append(ys[-1])
            ax.step(xs, ys, where='post', lw=1.4, color='#c0392b' if nm=='stall' else '#2c3e50'); ax.set_ylim(-.2,1.3); ax.set_yticks([])
        ax.set_ylabel(nm, rotation=0, ha='right', va='center', fontsize=9)
        ax.grid(axis='x', alpha=.3)
    axs[-1].set_xlabel('thoi gian (ns)'); fig.suptitle(title); fig.tight_layout(); fig.savefig(fn, dpi=110); print('->', fn)
sig = parse('soc.vcd')
# giao dich APB dau tien = lenh sw GPIO: tim cuc stall dau tien
st = sig['stall']; first = next(t for t,v in st if v == 1)
draw(sig, first-60000, first+160000, 'APB zero-wait: sw vao GPIO (CPU dung 2 chu ky, PC dung yen)', '../docs/wave1_apb_gpio.png')
# stall dai nhat
runs, start = [], None
for t,v in st:
    if v == 1 and start is None: start = t
    if v == 0 and start is not None: runs.append((t-start, start, t)); start = None
L, s, e = max(runs)
draw(sig, s-60000, s+L+80000, f'Wait state UART: stall = {L//20000} chu ky, PC dung yen den khi PREADY=1', '../docs/wave2_uart_stall.png')
