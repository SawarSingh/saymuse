#!/usr/bin/env python3
"""Generates the Saymuse demo scenes (HyperFrames). Run: python3 gen.py <project dir>"""
import json, os, sys

OUT = sys.argv[1]
W, H = 1920, 1200
INK, LILAC, CORAL = "#16141F", "#8B7CF6", "#F59E8B"   # Saymuse's own colours: the pill and icon only
BG, FG, MUTED_FG, BORDER, CARD, MUTED = "#020808", "#F4FBFB", "#9BB1B4", "#173036", "#071113", "#0D1C1F"   # portfolio theme
ACCENT, ACCENT2 = "#0CE3FF", "#590CFF"
GRAD = "linear-gradient(100deg, #B0FFFA 0%, #0CE3FF 45%, #A78BFA 100%)"   # the portfolio's .gradient-text
BARS = [0.42, 0.78, 1.0, 0.55, 0.92, 0.7, 0.36]

BASE_CSS = f"""
#root {{ position: absolute; inset: 0; font-family: Poppins, sans-serif; color: {FG}; }}
.grad {{ background: {GRAD}; -webkit-background-clip: text; background-clip: text; color: transparent; }}
.title {{ position: absolute; left: 120px; top: 300px; width: 540px; font-size: 64px; line-height: 1.08;
  font-weight: 600; letter-spacing: -0.02em; opacity: 0; }}
.speech {{ position: absolute; left: 120px; top: 520px; width: 540px; font-size: 36px; line-height: 1.5;
  font-weight: 400; color: {MUTED_FG}; }}
.mic {{ display: block; width: 40px; height: 40px; margin-bottom: 14px; opacity: 0; }}
.tok {{ display: inline-block; position: relative; margin-right: 0.26em; opacity: 0; }}
.tok .strike {{ position: absolute; left: -2px; right: -2px; top: 54%; height: 4px; border-radius: 2px;
  background: #A78BFA; transform-origin: left center; opacity: 0; }}
.key {{ position: absolute; left: 120px; top: 930px; width: 140px; height: 140px; border-radius: 26px;
  background: {CARD}; border: 1px solid {BORDER}; box-shadow: 0 10px 0 #0B1A1D, 0 18px 30px rgba(0,0,0,.5); opacity: 0; }}
.key .fn {{ position: absolute; right: 22px; top: 18px; font-size: 34px; font-weight: 500; color: {FG}; }}
.key svg {{ position: absolute; left: 22px; bottom: 22px; width: 36px; height: 36px; }}
.key .x2 {{ position: absolute; left: 160px; top: 44px; font-size: 40px; font-weight: 600; color: {ACCENT}; opacity: 0; }}
.win {{ position: absolute; left: 720px; top: 150px; width: 1080px; height: 860px; background: {CARD};
  border-radius: 20px; box-shadow: 0 30px 70px rgba(0,0,0,.55), 0 0 0 1px {BORDER}; overflow: hidden; }}
.bar {{ height: 64px; border-bottom: 1px solid {BORDER}; display: flex; align-items: center; justify-content: center;
  font-size: 32px; font-weight: 500; color: {MUTED_FG}; position: relative; }}
.lights {{ position: absolute; left: 24px; top: 23px; display: flex; gap: 10px; }}
.lights i {{ width: 18px; height: 18px; border-radius: 50%; display: block; }}
.pill {{ position: absolute; left: 960px; top: 1088px; height: 76px; border-radius: 38px; padding: 0 32px;
  display: flex; align-items: center; gap: 20px; background: rgba(22,20,31,.94); color: rgba(255,255,255,.9);
  font-size: 31px; font-weight: 600; white-space: nowrap; opacity: 0;
  box-shadow: 0 0 0 2px rgba(139,124,246,.55), 0 10px 24px rgba(0,0,0,.30); }}
.dot {{ width: 16px; height: 16px; border-radius: 50%; background: {CORAL}; }}
.wave {{ display: flex; align-items: center; gap: 6px; height: 48px; }}
.wave i {{ display: block; width: 6px; height: 48px; border-radius: 3px;
  background: linear-gradient(90deg, {LILAC}, {CORAL}); }}
.field {{ position: absolute; left: 32px; right: 32px; bottom: 32px; height: 80px; border: 2px solid {BORDER}; background: {MUTED};
  border-radius: 40px; font-size: 32px; display: flex; align-items: center; padding: 0 30px; white-space: nowrap; }}
.ph {{ color: #7F979A; position: absolute; left: 30px; }}
.caret {{ display: inline-block; width: 3px; height: 40px; background: {ACCENT}; margin-left: 2px; vertical-align: middle; }}
.paste {{ position: relative; opacity: 0; }}
.hl {{ position: absolute; left: -6px; right: -6px; top: -4px; bottom: -4px; border-radius: 8px;
  background: rgba(12,227,255,.25); opacity: 0; }}
.bub {{ position: absolute; max-width: 700px; padding: 18px 28px; border-radius: 30px; font-size: 32px; line-height: 1.35; }}
.bub.in {{ left: 40px; background: {MUTED}; border: 1px solid {BORDER}; color: {FG}; }}
.bub.out {{ right: 40px; background: {ACCENT}; color: {BG}; font-weight: 500; opacity: 0; }}
"""

WIN_LIGHTS = '<span class="lights"><i style="background:#FF5F57"></i><i style="background:#FEBC2E"></i><i style="background:#28C840"></i></span>'
GLOBE = f'<svg viewBox="0 0 24 24" fill="none" stroke="#9BB1B4" stroke-width="1.8"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/></svg>'
MIC = f'<svg class="mic" id="{{p}}-mic" viewBox="0 0 24 24" fill="none" stroke="#0CE3FF" stroke-width="2" stroke-linecap="round"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/></svg>'
WAND = f'<svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="url(#g)" stroke-width="2" stroke-linecap="round"><defs><linearGradient id="g" x1="0" x2="1"><stop offset="0" stop-color="{LILAC}"/><stop offset="1" stop-color="{CORAL}"/></linearGradient></defs><path d="M4 20 15 9M14 4v3M12.5 5.5h3M19 9v3M17.5 10.5h3M8 4v2M7 5h2"/></svg>'


def win(p, title, body, extra_cls=""):
    return f'<div class="win {extra_cls}" id="{p}-win"><div class="bar">{WIN_LIGHTS}{title}</div>{body}</div>'


def key(p, x2=False):
    return (f'<div class="key" id="{p}-key"><span class="fn">fn</span>{GLOBE}'
            + (f'<span class="x2" id="{p}-x2">×2</span>' if x2 else "") + "</div>")


def pills(p, variants):
    """variants: list of (suffix, inner_html). Each pill is centred on x=960 via xPercent in the timeline."""
    out = []
    for suf, inner in variants:
        out.append(f'<div class="pill" id="{p}-pill-{suf}">{inner}</div>')
    return "\n".join(out)


def wave_pill(p, suf="rec", label=""):
    bars = "".join(f'<i id="{p}-{suf}-b{i}"></i>' for i in range(16))
    lab = f'<span>{label}</span>' if label else ""
    return (suf, f'<span class="dot" id="{p}-{suf}-dot"></span><span class="wave">{bars}</span>{lab}')


def polish_pill():
    return ("pol", f'{WAND}<span>Polishing</span>')


def speech(p, tokens):
    spans = []
    for i, (txt, filler) in enumerate(tokens):
        strike = f'<span class="strike" id="{p}-s{i}"></span>' if filler else ""
        spans.append(f'<span class="tok" id="{p}-t{i}">{txt}{strike}</span>')
    return f'<div class="speech" id="{p}-speech">{MIC.format(p=p)}{"".join(spans)}</div>'


def titles(p, lines):
    return "\n".join(f'<div class="title" id="{p}-title{i}">{l}</div>' for i, l in enumerate(lines))


# ---------------------------------------------------------------- timeline helpers (JS)
JS_HELPERS = """
const tl = gsap.timeline({ paused: true });
const P = (s) => document.querySelector(s);
function titleIn(sel, t) {
  tl.fromTo(sel, { opacity: 1, clipPath: "inset(0 100% 0 0)" }, { opacity: 1, clipPath: "inset(0 0% 0 0)", duration: 0.34, ease: "power3.out" }, t);
}
function titleOut(sel, t) { tl.to(sel, { opacity: 0, duration: 0.2, ease: "power2.in" }, t); }
function winEnter(sel, t) { tl.fromTo(sel, { x: 1300 }, { x: 0, duration: 0.55, ease: "power2.out" }, t); }
function winExit(sel, t) { tl.to(sel, { x: -1500, duration: 0.5, ease: "power2.in" }, t); }
function keyShow(sel, t) { tl.set(sel, { y: 0, scale: 0.9, opacity: 0 }, 0); tl.to(sel, { opacity: 1, scale: 1, duration: 0.25, ease: "power3.out" }, t); }
function keyDown(sel, t) { tl.to(sel, { y: 8, duration: 0.07, ease: "power2.out" }, t); }
function keyUp(sel, t) { tl.to(sel, { y: 0, duration: 0.1, ease: "power2.out" }, t); }
function pillIn(sel, t) {   // the app fades its pill in over ~0.12 s
  tl.fromTo(sel, { opacity: 0, xPercent: -50 }, { opacity: 1, xPercent: -50, duration: 0.13, ease: "none" }, t);
}
function pillOut(sel, t) { tl.to(sel, { opacity: 0, duration: 0.15, ease: "none" }, t); }
function pillSet(sel) { tl.set(sel, { xPercent: -50 }, 0); }
function dotPulse(sel, t0, t1) {
  for (let t = t0, on = true; t < t1; t += 0.7, on = !on)
    tl.to(sel, { scale: on ? 1 : 0.65, opacity: on ? 1 : 0.6, duration: 0.7, ease: "sine.inOut" }, t);
}
function wave(prefix, t0, t1, seed) {
  // Rolling level history like the app: each step pushes a new level on the right.
  let s = seed; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647;
  const N = 16, step = 1 / 12, levels = [];
  const steps = Math.ceil((t1 - t0) / step) + N;
  for (let k = 0; k < steps; k++) {
    const env = 0.55 + 0.45 * Math.abs(Math.sin(k * 0.37) * Math.sin(k * 0.11 + 1));
    levels.push(Math.min(1, Math.max(0.17, env * (0.35 + 0.75 * rnd()))));
  }
  for (let i = 0; i < N; i++) tl.set(`#${prefix}-b${i}`, { scaleY: 0.17 }, 0);
  for (let k = 0; t0 + k * step < t1; k++)
    for (let i = 0; i < N; i++) {
      const j = k - (N - 1 - i);
      tl.set(`#${prefix}-b${i}`, { scaleY: j >= 0 ? levels[j] : 0.17 }, t0 + k * step);
    }
}
function words(prefix, n, t0, t1) {
  const gap = (t1 - t0) / n;
  for (let i = 0; i < n; i++)
    tl.fromTo(`#${prefix}-t${i}`, { opacity: 0, scale: 0.92 }, { opacity: 1, scale: 1, duration: 0.16, ease: "power3.out" }, t0 + i * gap);
}
function wordsAt(prefix, times) {
  times.forEach((t, i) =>
    tl.fromTo(`#${prefix}-t${i}`, { opacity: 0, scale: 0.92 }, { opacity: 1, scale: 1, duration: 0.16, ease: "power3.out" }, t));
}
function strike(prefix, idx, t0) {
  idx.forEach((i, k) => {
    tl.fromTo(`#${prefix}-s${i}`, { opacity: 1, scaleX: 0 }, { scaleX: 1, duration: 0.22, ease: "power2.out" }, t0 + k * 0.12);
    tl.to(`#${prefix}-t${i}`, { opacity: 0.35, duration: 0.25 }, t0 + k * 0.12 + 0.18);
  });
}
function paste(sel, hl, t) {
  tl.set(sel, { opacity: 1 }, t);
  tl.fromTo(hl, { opacity: 1 }, { opacity: 0, duration: 0.7, ease: "power1.out" }, t + 0.15);
}
function caret(sel, t0, t1) {
  for (let t = t0, on = false; t < t1; t += 0.5, on = !on) tl.set(sel, { opacity: on ? 1 : 0 }, t);
}
"""


def scene(p, dur, body, js, extra_css=""):
    return f"""<template>
  <style>{BASE_CSS}{extra_css}</style>
  <div id="root" data-composition-id="{p}" data-width="{W}" data-height="{H}">
{body}
  </div>
  <script>
{JS_HELPERS}
{js}
    window.__timelines["{p}"] = tl;
  </script>
</template>
"""


def toks(spec):
    """'um*|so*|can we' -> tokens; * marks a filler."""
    return [(t.rstrip("*"), t.endswith("*")) for t in spec.split("|")]


def field(p, placeholder, pasted, caret_id=True):
    return (f'<div class="field" id="{p}-field"><span class="ph" id="{p}-ph">{placeholder}</span>'
            f'<span class="paste" id="{p}-paste"><span class="hl" id="{p}-hl"></span>{pasted}</span>'
            f'<span class="caret" id="{p}-caret"></span></div>')


# ================================================================ S1: chat
def s1():
    p, dur = "s1", 13.0
    T = toks("um*|so*|like*|can we,*|can we|move the call|to 3,*|no wait,*|4")
    body = "\n".join([
        titles(p, ["Hold fn. Talk.", "Let go. Clean text appears."]),
        speech(p, T),
        key(p),
        win(p, "Priya", f"""
<div class="bub in" style="top:110px">Are we still on for the call at 3?</div>
<div class="bub out" id="{p}-sent" style="top:220px">Can we move the call to 4</div>
<div class="bub in" id="{p}-typing" style="top:330px; opacity:0; padding:22px 30px">• • •</div>
<div class="bub in" id="{p}-reply" style="top:330px; opacity:0">4 works, see you then</div>
{field(p, "Message", "Can we move the call to 4")}"""),
        pills(p, [wave_pill(p), polish_pill()]),
    ])
    js = f"""
pillSet("#{p}-pill-rec"); pillSet("#{p}-pill-pol");
tl.fromTo("#{p}-win", {{ scale: 0.985 }}, {{ scale: 1, duration: 0.6, ease: "power2.out" }}, 0);
caret("#{p}-caret", 0, 6.75);
// frame 0 is the thumbnail: the title and the key are already there
tl.set("#{p}-title0", {{ opacity: 1, clipPath: "inset(0 0% 0 0)" }}, 0);
tl.set("#{p}-key", {{ opacity: 1, scale: 1, y: 0 }}, 0); keyDown("#{p}-key", 0.95);
pillIn("#{p}-pill-rec", 1.0); dotPulse("#{p}-rec-dot", 1.0, 5.4); wave("{p}-rec", 1.0, 5.4, 7);
tl.fromTo("#{p}-mic", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.2 }}, 1.05);
wordsAt("{p}", [0.04, 0.35, 0.60, 1.23, 1.66, 1.81, 2.38, 3.14, 3.52].map((t) => 1.1 + t));
keyUp("#{p}-key", 5.4); pillOut("#{p}-pill-rec", 5.4); pillIn("#{p}-pill-pol", 5.45);
strike("{p}", [0, 1, 2, 3, 6, 7], 5.55);
pillOut("#{p}-pill-pol", 6.65);
tl.set("#{p}-ph", {{ opacity: 0 }}, 6.75); paste("#{p}-paste", "#{p}-hl", 6.75);
tl.set("#{p}-caret", {{ opacity: 1 }}, 6.75); caret("#{p}-caret", 7.25, 9.3);
titleOut("#{p}-title0", 6.8); titleIn("#{p}-title1", 7.05);
// send: the field text becomes the sent bubble
tl.to("#{p}-paste", {{ opacity: 0, duration: 0.15 }}, 9.35);
tl.set("#{p}-ph", {{ opacity: 1 }}, 9.5);
tl.fromTo("#{p}-sent", {{ opacity: 0, y: 560, scale: 0.9 }}, {{ opacity: 1, y: 0, scale: 1, duration: 0.45, ease: "power3.out" }}, 9.35);
tl.fromTo("#{p}-typing", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.15 }}, 9.95);
tl.to("#{p}-typing", {{ opacity: 0, duration: 0.1 }}, 10.6);
tl.fromTo("#{p}-reply", {{ opacity: 0, scale: 0.92 }}, {{ opacity: 1, scale: 1, duration: 0.25, ease: "power3.out" }}, 10.65);
winExit("#{p}-win", 12.45);
tl.to(["#{p}-title1", "#{p}-speech", "#{p}-key"], {{ opacity: 0, duration: 0.25 }}, 12.4);
"""
    return p, dur, scene(p, dur, body, js)


# ================================================================ S2: mail
def s2():
    p, dur = "s2", 9.9
    T = toks("hey priya|so*|um*|can we push|tomorrow's call|to|like*|4 pm")
    mail = f"""
<div style="padding:10px 40px; font-size:32px;">
  <div style="padding:22px 0; border-bottom:1px solid #173036"><span style="color:#9BB1B4">To: </span>Priya Sharma</div>
  <div style="padding:22px 0; border-bottom:1px solid #173036"><span style="color:#9BB1B4">Subject: </span>Tomorrow's call</div>
  <div style="padding:30px 0; font-size:32px; line-height:1.5; position:relative">
    <span class="paste" id="{p}-paste"><span class="hl" id="{p}-hl"></span>Hey Priya, can we push tomorrow's call to 4 PM?</span><span class="caret" id="{p}-caret"></span>
  </div>
</div>"""
    body = "\n".join([
        titles(p, ["Formal in email."]),
        speech(p, T), key(p),
        win(p, "New Message", mail),
        pills(p, [wave_pill(p), polish_pill()]),
    ])
    js = f"""
pillSet("#{p}-pill-rec"); pillSet("#{p}-pill-pol");
winEnter("#{p}-win", 0); caret("#{p}-caret", 0.6, 6.45);
titleIn("#{p}-title0", 0.4);
keyShow("#{p}-key", 0.6); keyDown("#{p}-key", 0.9);
pillIn("#{p}-pill-rec", 0.95); dotPulse("#{p}-rec-dot", 0.95, 5.3); wave("{p}-rec", 0.95, 5.3, 11);
tl.fromTo("#{p}-mic", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.2 }}, 1.0);
wordsAt("{p}", [0.09, 0.85, 1.06, 1.59, 2.00, 2.78, 2.91, 3.26].map((t) => 1.05 + t));
keyUp("#{p}-key", 5.3); pillOut("#{p}-pill-rec", 5.3); pillIn("#{p}-pill-pol", 5.35);
strike("{p}", [1, 2, 6], 5.45);
pillOut("#{p}-pill-pol", 6.35);
paste("#{p}-paste", "#{p}-hl", 6.45); tl.set("#{p}-caret", {{ opacity: 1 }}, 6.45); caret("#{p}-caret", 6.95, 9.3);
winExit("#{p}-win", 9.35);
tl.to(["#{p}-title0", "#{p}-speech", "#{p}-key"], {{ opacity: 0, duration: 0.25 }}, 9.3);
"""
    return p, dur, scene(p, dur, body, js)


# ================================================================ S3: notes, hands-free
def s3():
    p, dur = "s3", 16.0
    T = toks("okay so*|notes from today's call|um*|they want the launch|moved to next monday,|a lighter home page|and uh*|a booking form|that works on mobile")
    notes = f"""
<div style="padding:40px 56px;">
  <div style="font-size:32px; color:#9BB1B4">5 December 2026</div>
  <div style="font-size:46px; font-weight:700; margin:14px 0 26px">Client call</div>
  <div style="font-size:32px; line-height:1.55; position:relative; max-width:960px">
    <span class="paste" id="{p}-paste" style="display:inline" data-hold><span class="hl" id="{p}-hl"></span>Notes from today's call: they want the launch moved to next Monday, a lighter home page, and a booking form that works on mobile.</span><span class="caret" id="{p}-caret"></span>
  </div>
</div>"""
    body = "\n".join([
        titles(p, ["Double-tap fn for hands-free.", "Tap fn again to finish."]),
        speech(p, T), key(p, x2=True),
        win(p, "Notes", notes),
        pills(p, [wave_pill(p, "hf", "Hands-free · tap fn to finish"), polish_pill()]),
    ])
    js = f"""
pillSet("#{p}-pill-hf"); pillSet("#{p}-pill-pol");
winEnter("#{p}-win", 0); caret("#{p}-caret", 0.6, 12.45);
titleIn("#{p}-title0", 0.4);
keyShow("#{p}-key", 0.6);
keyDown("#{p}-key", 0.95); keyUp("#{p}-key", 1.05); keyDown("#{p}-key", 1.25); keyUp("#{p}-key", 1.35);
tl.fromTo("#{p}-x2", {{ opacity: 0, scale: 0.8 }}, {{ opacity: 1, scale: 1, duration: 0.2, ease: "power3.out" }}, 1.3);
tl.to("#{p}-x2", {{ opacity: 0, duration: 0.3 }}, 2.6);
pillIn("#{p}-pill-hf", 1.3); dotPulse("#{p}-hf-dot", 1.3, 11.2); wave("{p}-hf", 1.3, 11.2, 23);
tl.fromTo("#{p}-mic", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.2 }}, 1.4);
wordsAt("{p}", [0.05, 0.85, 2.73, 2.96, 4.15, 5.49, 7.03, 7.50, 8.45].map((t) => 1.5 + t));
titleOut("#{p}-title0", 9.0); titleIn("#{p}-title1", 9.2);
keyDown("#{p}-key", 11.2); keyUp("#{p}-key", 11.3);
pillOut("#{p}-pill-hf", 11.3); pillIn("#{p}-pill-pol", 11.35);
strike("{p}", [0, 2, 6], 11.45);
pillOut("#{p}-pill-pol", 12.35);
paste("#{p}-paste", "#{p}-hl", 12.45); tl.set("#{p}-caret", {{ opacity: 1 }}, 12.45);
winExit("#{p}-win", 15.45);
tl.to(["#{p}-title1", "#{p}-speech", "#{p}-key"], {{ opacity: 0, duration: 0.25 }}, 15.4);
"""
    return p, dur, scene(p, dur, body, js, extra_css=f"#{p}-speech {{ font-size: 32px; }}")


# ================================================================ S4: learning a word
def s4():
    p, dur = "s4", 12.6
    extra = f"""
.wrongwrap {{ position: relative; display: inline-block; }}
.wrong {{ text-decoration: underline wavy #FF5C70; text-decoration-thickness: 2px; text-underline-offset: 8px; }}
.sel {{ position: absolute; left: -4px; right: -4px; top: -2px; bottom: -2px; border-radius: 6px; background: rgba(12,227,255,.3); opacity: 0; }}
.right {{ position: absolute; left: 0; top: 0; white-space: nowrap; }}
.right b {{ font-weight: 400; opacity: 0; }}
.name {{ position: relative; }}
.name .hl2 {{ position: absolute; left: -6px; right: -6px; top: -4px; bottom: -4px; border-radius: 8px; background: rgba(167,139,250,.35); opacity: 0; }}
#{p}-cursor {{ position: absolute; left: 0; top: 0; width: 54px; height: 76px; opacity: 0; }}
"""
    letters = "".join(f'<b id="{p}-r{i}">{c}</b>' for i, c in enumerate("Jaskaran"))
    fld = (f'<div class="field" id="{p}-field"><span class="ph" id="{p}-ph">Message</span>'
           f'<span class="paste" id="{p}-paste"><span class="hl" id="{p}-hl"></span>Send it to '
           f'<span class="wrongwrap"><span class="sel" id="{p}-sel"></span><span class="wrong" id="{p}-wrong">JustKran</span>'
           f'<span class="right">{letters}</span></span></span>'
           f'<span class="paste" id="{p}-paste2" style="position:absolute; left:30px"><span class="hl" id="{p}-hl2"></span>'
           f'<span class="name"><span class="hl2" id="{p}-hl3"></span>Jaskaran</span>, can you review it by Friday?</span>'
           f'<span class="caret" id="{p}-caret"></span></div>')
    body = "\n".join([
        titles(p, ["Fix a word once.", "It remembers next time."]),
        key(p),
        win(p, "Design team", f"""
<div class="bub in" style="top:110px">Who should review the draft?</div>
<div class="bub out" id="{p}-sent" style="top:220px">Send it to Jaskaran</div>
{fld}"""),
        pills(p, [wave_pill(p), polish_pill(), ("learn", '<span>Learned “Jaskaran”</span>'), wave_pill(p, "rec2"), ("pol2", f'{WAND}<span>Polishing</span>')]),
        f'<svg id="{p}-cursor" viewBox="0 0 18 26"><path d="M1 1v21l5.2-5 3.6 8 3.4-1.5-3.6-7.8H17z" fill="#F4FBFB" stroke="#020808" stroke-width="1.4" stroke-linejoin="round"/></svg>',
    ])
    js = f"""
["rec","pol","learn","rec2","pol2"].forEach((s) => pillSet(`#{p}-pill-${{s}}`));
winEnter("#{p}-win", 0); caret("#{p}-caret", 0.6, 2.85);
titleIn("#{p}-title0", 0.4);
keyShow("#{p}-key", 0.55); keyDown("#{p}-key", 0.75);
pillIn("#{p}-pill-rec", 0.8); dotPulse("#{p}-rec-dot", 0.8, 2.4); wave("{p}-rec", 0.8, 2.4, 31);
keyUp("#{p}-key", 2.4); pillOut("#{p}-pill-rec", 2.4); pillIn("#{p}-pill-pol", 2.45); pillOut("#{p}-pill-pol", 2.8);
tl.set("#{p}-ph", {{ opacity: 0 }}, 2.85); paste("#{p}-paste", "#{p}-hl", 2.85);
tl.set("#{p}-caret", {{ opacity: 0 }}, 2.85);
// the cursor comes in and fixes the misheard name
tl.fromTo("#{p}-cursor", {{ opacity: 1, x: 1880, y: 1180 }}, {{ opacity: 1, x: 1028, y: 922, duration: 0.6, ease: "power2.inOut" }}, 3.15);
tl.fromTo("#{p}-cursor", {{ scale: 1 }}, {{ scale: 0.88, duration: 0.06, yoyo: true, repeat: 3 }}, 3.8);
tl.fromTo("#{p}-sel", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.05 }}, 3.9);
tl.set(["#{p}-wrong", "#{p}-sel"], {{ opacity: 0 }}, 4.2);
for (let i = 0; i < 8; i++) tl.set(`#{p}-r${{i}}`, {{ opacity: 1 }}, 4.2 + i * 0.07);
tl.to("#{p}-cursor", {{ x: 1300, y: 1100, opacity: 0, duration: 0.4, ease: "power2.in" }}, 4.85);
pillIn("#{p}-pill-learn", 4.9); pillOut("#{p}-pill-learn", 6.1);
titleOut("#{p}-title0", 5.05); titleIn("#{p}-title1", 5.25);
// send it, then dictate again: the name now comes out right
tl.to("#{p}-paste", {{ opacity: 0, duration: 0.12 }}, 5.6);
tl.fromTo("#{p}-sent", {{ opacity: 0, y: 560, scale: 0.9 }}, {{ opacity: 1, y: 0, scale: 1, duration: 0.42, ease: "power3.out" }}, 5.6);
tl.set("#{p}-ph", {{ opacity: 1 }}, 5.75);
keyDown("#{p}-key", 6.2); pillIn("#{p}-pill-rec2", 6.25); dotPulse("#{p}-rec2-dot", 6.25, 8.85); wave("{p}-rec2", 6.25, 8.85, 47);
keyUp("#{p}-key", 8.85); pillOut("#{p}-pill-rec2", 8.85); pillIn("#{p}-pill-pol2", 8.9); pillOut("#{p}-pill-pol2", 9.4);
tl.set("#{p}-ph", {{ opacity: 0 }}, 9.45); paste("#{p}-paste2", "#{p}-hl2", 9.45);
tl.fromTo("#{p}-hl3", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.2 }}, 9.55);
tl.to(["#{p}-title1", "#{p}-key"], {{ opacity: 0, duration: 0.25 }}, 12.0);
tl.to("#{p}-win", {{ opacity: 0, scale: 0.96, duration: 0.35, ease: "power2.in" }}, 12.0);
"""
    return p, dur, scene(p, dur, body, js, extra_css=extra)


# ================================================================ S5: end card
def s5():
    p, dur = "s5", 5.0
    extra = f"""
#{p}-claim {{ position: absolute; left: 0; right: 0; top: 330px; text-align: center; font-size: 64px; font-weight: 700;
  letter-spacing: -0.02em; opacity: 0; }}
#{p}-lock {{ position: absolute; left: 50%; top: 520px; display: flex; align-items: center; gap: 36px; }}
#{p}-icon {{ width: 220px; height: 220px; opacity: 0; }}
#{p}-word {{ font-size: 104px; font-weight: 700; letter-spacing: -0.03em; opacity: 0; }}
#{p}-cta {{ position: absolute; left: 0; right: 0; top: 820px; text-align: center; font-size: 36px; font-weight: 500;
  color: {MUTED_FG}; opacity: 0; }}
#{p}-cta span {{ background: {GRAD}; -webkit-background-clip: text; background-clip: text; color: transparent; font-weight: 600; }}
"""
    body = "\n".join([
        f'<div id="{p}-claim">Private dictation for <span class="grad">any Mac app.</span></div>',
        f'<div id="{p}-lock"><img id="{p}-icon" src="assets/saymuse-icon.png" alt="Saymuse icon"/><div id="{p}-word">Saymuse</div></div>',
        f'<div id="{p}-cta"><span>Free</span> · on-device · works offline</div>',
        pills(p, [wave_pill(p)]),
    ])
    js = f"""
pillSet("#{p}-pill-rec");
tl.set("#{p}-lock", {{ xPercent: -50 }}, 0);
titleIn("#{p}-claim", 0.2);
pillIn("#{p}-pill-rec", 0.9); wave("{p}-rec", 0.9, 1.6, 53);
// the pill rises into the middle and becomes the app icon
tl.to("#{p}-pill-rec", {{ y: -420, scale: 0.6, opacity: 0, duration: 0.55, ease: "power2.inOut" }}, 1.5);
tl.fromTo("#{p}-icon", {{ opacity: 0, scale: 0.5, rotate: -8 }}, {{ opacity: 1, scale: 1, rotate: 0, duration: 0.5, ease: "back.out(1.6)" }}, 1.85);
tl.fromTo("#{p}-word", {{ opacity: 1, clipPath: "inset(0 100% 0 0)" }}, {{ opacity: 1, clipPath: "inset(0 0% 0 0)", duration: 0.4, ease: "power3.out" }}, 2.3);
tl.fromTo("#{p}-cta", {{ opacity: 0 }}, {{ opacity: 1, duration: 0.3 }}, 2.75);
"""
    return p, dur, scene(p, dur, body, js, extra_css=extra)


SCENES = [s1(), s2(), s3(), s4(), s5()]
total = sum(d for _, d, _ in SCENES)

for p, d, html in SCENES:
    with open(os.path.join(OUT, "compositions", f"{p}.html"), "w") as f:
        f.write(html)

menu_icon = "".join(
    f'<rect x="{1 + i * 3.1:.1f}" y="{(16 - 14 * h) / 2:.1f}" width="1.9" height="{14 * h:.1f}" rx="0.95"/>' for i, h in enumerate(BARS))
hosts = []
t = 0.0
for i, (p, d, _) in enumerate(SCENES):
    hosts.append(f'''      <div id="{p}" class="clip" data-composition-id="{p}" data-composition-src="compositions/{p}.html"
        data-start="{t:g}" data-duration="{d:g}" data-track-index="1" data-track-kind="graphics"
        data-width="{W}" data-height="{H}" style="z-index:{i + 2}"></div>''')
    t += d

starts = {}
t = 0.0
for p_, d_, _ in SCENES:
    starts[p_] = t
    t += d_
A = []
def aud(id_, src, start, dur, lane, vol, mstart=0, fin=0, fout=0):
    extra = (f' data-media-start="{mstart:g}"' if mstart else "") + (f' data-fade-in="{fin:g}"' if fin else "") + (f' data-fade-out="{fout:g}"' if fout else "")
    A.append(f'      <audio id="{id_}" class="clip" src="{src}" data-start="{start:.3f}" data-duration="{dur:g}" data-track-index="{lane}" data-volume="{vol:g}"{extra}></audio>')
# the dictating voice (lane 10)
aud("vo-s1", "assets/voice/s1-dictation.wav", starts["s1"] + 1.1, 4.05, 10, 1, 0, 0, 0.12)
aud("vo-s2", "assets/voice/s2-dictation.wav", starts["s2"] + 1.05, 4.03, 10, 1, 0, 0, 0.12)
aud("vo-s3", "assets/voice/s3-dictation.wav", starts["s3"] + 1.5, 9.43, 10, 1, 0, 0, 0.12)
aud("vo-s4a", "assets/voice/s4-dictation-a.wav", starts["s4"] + 0.9, 1.32, 10, 1, 0, 0, 0.12)
aud("vo-s4b", "assets/voice/s4-dictation-b.wav", starts["s4"] + 6.35, 2.3, 10, 1, 0, 0, 0.12)
# effects (lane 11): each lands one frame after its picture
fx = []
for sc, tt in [("s1", 0.95), ("s2", 0.9), ("s3", 0.95), ("s3", 1.25), ("s3", 11.2), ("s4", 0.75), ("s4", 6.2)]:
    fx.append(("key", "assets/sfx/keyboard-key-press.mp3", starts[sc] + tt + 0.02, 0.35, 0.5, 0))
# Pasting makes no sound in the real app, and the end card stays quiet too.
for sc, tt in []:
    fx.append(("pop", "assets/sfx/soft-pop.wav", starts[sc] + tt + 0.03 - 0.03, 0.6, 0.45, 0.3))
for sc, tt in [("s1", 12.45), ("s2", 9.35), ("s3", 15.45)]:
    fx.append(("whoosh", "assets/sfx/whoosh.mp3", starts[sc] + tt - 0.05, 1.2, 0.35, 0.3))
for tt in (3.8, 3.95):
    fx.append(("click", "assets/sfx/mouse-click.mp3", starts["s4"] + tt + 0.02, 0.18, 0.4, 0.1))
for i, (kind, src, st, du, vol, ms) in enumerate(sorted(fx, key=lambda x: x[2])):
    aud(f"fx-{kind}-{i}", src, st, du, 11, vol, ms)
# music bed (lanes 12-13): the 30 s track, then a crossfade into a second pass to cover the film
aud("music-a", "assets/bgm/track.mp3", 0, 30, 12, 0.2, 0, 0, 2.5)
aud("music-b", "assets/bgm/track.mp3", 27.5, total - 27.5, 13, 0.2, 1.0, 2.5, 2.5)
audio_html = "\n".join(A)

index = f"""<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width={W}, height={H}" />
    <script src="https://cdn.jsdelivr.net/npm/gsap@3.15.0/dist/gsap.min.js"></script>
    <style>
      :root {{ --ground: {BG}; --ink: {FG}; }}
      * {{ margin: 0; padding: 0; box-sizing: border-box; }}
      html, body {{ margin: 0; width: {W}px; height: {H}px; overflow: hidden; background: var(--ground); }}
      #root {{ width: 100%; height: 100%; position: relative; font-family: Poppins, sans-serif; color: var(--ink); }}
      #desk {{ position: absolute; inset: 0; background: var(--ground); }}
      #menubar {{ position: absolute; left: 0; right: 0; top: 0; height: 44px; background: rgba(255,255,255,.55);
        display: flex; align-items: center; padding: 0 28px; font-size: 22px; font-weight: 500; gap: 34px; color: var(--ink); }}
      #menubar .sp {{ flex: 1; }}
      #menubar svg {{ width: 34px; height: 26px; fill: var(--ink); }}
    </style>
  </head>
  <body>
    <div id="root" data-composition-id="main" data-start="0" data-duration="{total:g}" data-width="{W}" data-height="{H}">
      <div id="desk" class="clip" data-composition-id="desk" data-composition-src="compositions/desk.html"
        data-start="0" data-duration="{total:g}" data-track-index="0" data-track-kind="graphics"
        data-width="{W}" data-height="{H}" style="z-index:1"></div>
{chr(10).join(hosts)}
{audio_html}
    </div>
    <script>
      const tl = gsap.timeline({{ paused: true }});
      window.__timelines["main"] = tl;
    </script>
  </body>
</html>
"""
desk = f"""<template>
  <style>
    #root {{ position: absolute; inset: 0; background-color: {BG}; font-family: Poppins, sans-serif; color: {FG};
      background-image: radial-gradient(circle at 78% 18%, rgba(12,227,255,.16), transparent 32%),
        radial-gradient(circle at 12% 82%, rgba(89,12,255,.14), transparent 30%),
        linear-gradient(rgba(23,48,54,.28) 1px, transparent 1px),
        linear-gradient(90deg, rgba(23,48,54,.28) 1px, transparent 1px);
      background-size: auto, auto, 64px 64px, 64px 64px; }}
    #menubar {{ position: absolute; left: 0; right: 0; top: 0; height: 44px; background: rgba(7,17,19,.72); border-bottom: 1px solid {BORDER};
      display: flex; align-items: center; padding: 0 28px; font-size: 22px; font-weight: 500; gap: 34px; }}
    #menubar .sp {{ flex: 1; }}
    #menubar svg {{ width: 34px; height: 26px; fill: {FG}; }}
  </style>
  <div id="root" data-composition-id="desk" data-width="{W}" data-height="{H}" data-no-timeline>
    <div id="menubar" data-layout-ignore><b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Window</span><span class="sp"></span>
      <svg viewBox="0 0 22 16" aria-label="Saymuse menu bar icon">{menu_icon}</svg><span>Fri 5 Dec 10:41</span></div>
  </div>
</template>
"""
with open(os.path.join(OUT, "compositions", "desk.html"), "w") as f:
    f.write(desk)
with open(os.path.join(OUT, "index.html"), "w") as f:
    f.write(index)
print(f"wrote {len(SCENES)} scenes, {total:g} s")
