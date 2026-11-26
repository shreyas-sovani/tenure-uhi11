import Link from 'next/link';
import { deployments } from '@/lib/addresses';

/*
  Tenure · landing, taste-skill software skeleton (Phase B).

  THE DEAL (fixed): palette cool-white-slate (off-white + teal, made for fintech — the ground of a
  trading terminal, precise not moody) · type instrument · hero collage · nav-centre (header already
  exists app-wide; not rebuilt here) · footer-dark · close-type · rhythm space · buttons solid ·
  mark ring · moment letters-assemble · grounds: hero bg-field (the page's one effect, a CSS
  grain-gradient ground — no WebGL anywhere, no shader card grounds), close bg-halo (on the dark
  footer; the soft-ground token contract is restored to the inverse side in the page CSS below),
  all middle sections plain flat tokens.

  Screens: hero / #pools-window / #ladder / #enforcement / #league / #rules / footer.closing —
  each exactly one screen. The notice strip and nav sit in a fixed stack out of flow, so main
  starts at y 0 and the kit's own geometry applies unmodified.
*/

const pageCss = `
/* ── the shell: the notice strip and nav are a fixed stack out of flow, so main starts at y 0
   and the kit's own section heights (calc(var(--h,1) * 100svh)) and paddings apply as printed */
main#top { overflow-x: clip; }
/* the fixed notice + nav stack (about 133px on a phone) sits over the page; the phone hero
   clears it and rests on the flat ground (a phone holds the effect's still) */
@media (max-width: 639px) {
  #top > .tn-hero { padding-top: 156px !important; padding-bottom: 0 !important; background: var(--p-bg) !important; }
  #top > .tn-hero .hero__art { background: var(--g-alt, #ecf0f2); }
  /* the window keeps its cut clear of the stage chips at its rows' end */
  #top > .tn-hero .tnw__body--list { padding-right: 40px; }
  /* one rhythm on a phone: every section the same paddings; the four sections whose
     content passes one phone screen take exactly two (--hm: 2), so every section
     starts on a screen boundary and nothing peeks into a neighbour's frame */
  #top > .tn { --padt: 96px; --padb: 96px; }
  #ladder, #enforcement, #rules { --hm: 2; }
  /* the league fits one phone screen once its paddings tighten */
  #league { --hm: 1; --padt: 72px; --padb: 72px; }
}
/* the close's primary matches the hero's fill exactly (one action, one look) */
.tn-foot .btn--primary { background: #201c19; color: var(--p-bg); }  /* the hero primary's exact computed fill */
/* the hero's secondary is an outline, not a third fill */
.tn .btn--secondary { background: transparent; border: 1px solid #d7dee2; color: var(--p-ink); }
/* fragment primaries are ink (cards.md); no teal fills inside mocks */
.tn .ui .btn--primary, .tn .ui button.primary { background: var(--p-ink); color: var(--p-bg); }
/* the desk's stage-count strip and league captions sit on solid ground, 4.5:1 */
.tnw__bar span, .tnw__pool small { color: var(--p-ink); }

/* Tailwind's scanner reads the kit's own CSS under public/ and emits its start-N utility (an
   inset-inline-start) over the kit's grid classes; the kit's start-N names a grid line, so the
   utility is voided on this page */
#top :is(.start-1, .start-2, .start-3, .start-4, .start-5, .start-6, .start-7, .start-8, .start-9, .start-10) { inset-inline-start: auto; }

/* ── late overrides (contrast + phone cuts), after every rule above ────────────────── */
.tnw__counts { color: var(--p-ink); }
.tnd__ctr small { color: var(--p-ink); }
#league .frame--split { background: var(--p-surface); }
.tnd__ctr b, .tnd__ctr small { background: var(--p-surface); padding: 2px 10px; border-radius: 4px; }
@media (max-width: 639px) {
  #top > .tn-hero .tnw__body--list { padding-right: 52px; padding-bottom: 44px; }
}

/* the dealt close ground on the dark footer: bg-halo's soft-ground contract resets the page
   tokens to the light side; the footer's own inverse tokens are restored one class higher */
.tn-foot.bg-halo {
  --bg: var(--p-inv-bg); --surface: var(--p-inv-surface); --ink: var(--p-inv-ink); --muted: var(--p-inv-muted);
  --accent: var(--p-inv-accent); --accent-ink: var(--p-inv-accent-ink); --card: var(--p-inv-surface);
  --action: var(--p-inv-action); --action-ink: var(--p-inv-action-ink);
}
.tn-foot.bg-halo { --halo-x: 32%; --halo-y: 30%; }

/* ── hero: the collage frame's lit ground (sand tokens, one soft light, fine grain) ────── */
.tn-hero .hero__art {
  background:
    radial-gradient(70% 60% at 18% 12%, color-mix(in oklab, var(--ground-surface) 80%, white), transparent 70%),
    radial-gradient(60% 50% at 90% 100%, color-mix(in oklab, var(--ground-bg) 80%, var(--ground-accent)), transparent 70%),
    var(--ground-bg);
}
.tn-hero .hero__art::after { content: ""; position: absolute; inset: 0; pointer-events: none; opacity: .22; mix-blend-mode: multiply;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='2' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 .3 0 0 0 0 .3 0 0 0 0 .3 0 0 0 .55 0'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E"); }
.tn-hero .hero__art > .ly-piece { border-radius: 10px; box-shadow: 0 0 0 1px rgb(0 0 0 / .07), 0 18px 40px -24px rgb(0 0 0 / .35); }
.tn-hero .hero__art > .ly-piece--note { left: var(--s-6); bottom: var(--s-6); width: 300px; z-index: 2; background: var(--p-bg); }
/* the window runs from the frame's top inset through its bottom edge (cut by --ly-cut) and its
   rows share the height, so the cut always falls on content, never on empty surface */
.tn-hero .ly-piece--main { bottom: calc(-1 * var(--ly-cut)); }
.tn-hero .tnw { height: 100%; }
.tn-hero .tnw__body { flex: 1; }
.tn-hero .tnw__side { display: flex; flex-direction: column; }
.tn-hero .tnw__row { flex: 1; }
.tn-hero .tnw__main { flex: 1; }
.tn-hero .tnw__main dl { display: flex; flex-direction: column; flex: 1; margin: 0; }
.tn-hero .tns { flex: 1; align-content: center; }

/* the strategy desk window (hero cut + the app frame share these rows) */
.tnw { display: flex; flex-direction: column; width: 100%; min-height: 0; background: var(--p-bg); color: var(--p-ink);
  font-family: var(--font-text); text-align: left; }
.tnw__bar { display: flex; align-items: center; gap: 10px; height: 40px; padding: 0 12px; flex: none;
  border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 10%, transparent); }
.tnw__bar .ui-brand { width: 14px; height: 14px; color: var(--p-accent); }
.tnw__bar span { font-size: 13px; line-height: 16px; color: var(--p-muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.tnw__bar b { font-weight: 500; color: var(--p-ink); }
.tnw__body { display: grid; grid-template-columns: minmax(0, 5fr) minmax(0, 6fr); min-height: 0; flex: 1; }
.tnw__side { border-right: 1px solid color-mix(in oklab, var(--p-ink) 10%, transparent); min-width: 0; }
.tnw__pool { padding: 12px 14px 10px; border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 10%, transparent); }
.tnw__pool b { display: block; font-size: 13px; font-weight: 500; line-height: 18px; }
.tnw__pool small { display: block; margin-top: 2px; font-size: 13px; line-height: 17px; color: var(--p-muted); }
.tnw__row { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: center; gap: 10px;
  padding: 9px 14px; border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 7%, transparent); }
.tnw__row .tnw__name { font-size: 13px; font-weight: 500; line-height: 17px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.tnw__row small { display: block; font-size: 13px; line-height: 16px; color: var(--p-muted); }
.tnw__row.is-sel { background: color-mix(in oklab, var(--p-ink) 4%, var(--p-bg)); }
.tnw__counts { padding: 10px 14px; font-size: 13px; line-height: 17px; color: var(--p-muted); }
.tnw__body--list, .tnw__body--open { grid-template-columns: minmax(0, 1fr); }
.tnw__body--list .tnw__side { border-right: 0; }
.tnw__main dl { margin: 0; }
.tnw__st { display: inline-flex; align-items: center; justify-self: start; height: 20px; padding: 0 7px; border-radius: 5px;
  font-size: 13px; font-weight: 500; line-height: 20px; white-space: nowrap; color: var(--p-muted);
  box-shadow: inset 0 0 0 1px color-mix(in oklab, var(--p-ink) 14%, transparent); }
.tnw__st.is-funded { color: #046c4d; background: #e2f2ec; box-shadow: inset 0 0 0 1px #bfe0d4; }
.tnw__st.is-seeded { color: #0b5a83; background: #e3f0f7; box-shadow: inset 0 0 0 1px #c2dcec; }
.tnw__st.is-shadow { color: var(--p-muted); }
.tnw__main { min-width: 0; display: flex; flex-direction: column;
  padding-right: 48px; }   /* the frame cuts empty margin, never the figures */
.tnw__main .tnw__sh { display: flex; align-items: center; gap: 10px; padding: 12px 14px 10px;
  border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 10%, transparent); }
.tnw__main .tnw__sh b { font-size: 13px; font-weight: 500; line-height: 18px; }
.tnw__main .tnw__sh .tnw__st { margin-left: auto; }
.tns { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: baseline; gap: 12px;
  padding: 10px 14px; border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 7%, transparent); }
.tns:last-child { border-bottom: 0; }
.tns dt { font-size: 13px; line-height: 17px; color: var(--p-muted); }
.tns dd { margin: 0; font-size: 13px; line-height: 17px; color: var(--p-ink); text-align: right; }
.tns dd small { color: var(--p-muted); }
.tns__meter { grid-column: 1 / -1; height: 4px; border-radius: 2px; background: color-mix(in oklab, var(--p-ink) 8%, transparent);
  overflow: hidden; align-self: center; }
.tns__meter i { display: block; height: 100%; border-radius: 2px; background: var(--p-accent); }
@media (max-width: 639px) { .tnw__side { display: none; } .tnw__body { grid-template-columns: minmax(0, 1fr); } .tnw__main { padding-right: 16px; } }

/* the hero's small result card: three steps arrive, the fee is the accent */
.tnc { padding: 14px 16px 10px; }
.tnc__row { display: flex; align-items: center; gap: 10px; padding: 7px 0; font-size: 13px; line-height: 17px; color: #3d4247;
  border-top: 1px solid rgb(0 0 0 / .06); }
.tnc__row:first-of-type { border-top: 0; }
.tnc__row i { width: 18px; height: 18px; border-radius: 50%; flex: none; display: grid; place-items: center;
  background: #e7f0f2; color: var(--p-ink); font-style: normal; font-size: 13px; font-weight: 500; }
.tnc__row b { font-weight: 500; color: var(--p-ink); }
.tnc__row.is-fee i, .tnc__row.is-fee b { background: var(--p-accent); }
.tnc__row.is-fee i { color: #fff; }
.tnc__row.is-fee b { color: var(--p-accent); background: none; }

/* ── #pools-window: the app frame (the product whole, once) ────────────────────────────── */
.app.ui { display: grid; grid-template-columns: minmax(0, 5fr) minmax(0, 7fr); margin-top: var(--s-7);
  background: var(--u-bg); border: 1px solid var(--u-border); border-radius: var(--u-r); box-shadow: var(--u-shadow); }
.app > .app__pane { position: relative; min-width: 0; min-height: 0; overflow: hidden; }
.app > .app__pane + .app__pane { border-left: 1px solid var(--u-line); }
.app > .app__pane > .ui-panel { width: 100%; height: 100%; border: 0; border-radius: 0; box-shadow: none; }
.app .tnw { height: 100%; }
.app .tnw__body { flex: 1; }
.app > .app__pane::after { content: ""; position: absolute; inset: auto 0 0 0; height: 64px;
  background: linear-gradient(transparent, var(--u-bg)); pointer-events: none; }
.app .ui-win { width: 100%; }
.app .ui-win__row .num { font-family: var(--font-mono); font-variant-numeric: tabular-nums; }
@media (min-width: 1024px) and (max-width: 1279px) { .app.ui { grid-template-columns: minmax(0, 4fr) minmax(0, 8fr); } }
@media (max-width: 1023px) {
  .app.ui { grid-template-columns: minmax(0, 1fr); grid-template-rows: auto minmax(0, 1fr); }
  .app > .app__pane--list { max-height: 252px; }
  .app > .app__pane--list::after { display: none; }
  .app .ui-win__side { display: none; }
  .app > .app__pane + .app__pane { border-left: 0; border-top: 1px solid var(--u-line); }
}
@media (max-width: 639px) {
  .app.ui { grid-template-rows: minmax(0, 1fr); }
  .app > .app__pane--list { display: none; }
  .app > .app__pane + .app__pane { border-top: 0; }
}

/* ── #ladder: the split's diagram frame and the step cards ─────────────────────────────── */
#ladder .frame--split { --ratio: 56%; }
#ladder .step-num { font-family: var(--font-mono); font-size: 13px; line-height: 26px; color: var(--muted); }

/* ── #enforcement: one --p-h for the group; custom fragments on the panels' lit ground ─── */
#enforcement .panel { --p-h: 120px; }
.tnf { width: 100%; padding: 12px 14px; font-family: var(--font-text); color: var(--p-ink); text-align: left; }
.tnf__head { display: flex; align-items: center; gap: 10px; padding-bottom: 8px; margin-bottom: 8px;
  border-bottom: 1px solid color-mix(in oklab, var(--p-ink) 9%, transparent); }
.tnf__head b { font-size: 13px; font-weight: 500; line-height: 18px; }
.tnf__head span { margin-left: auto; font-size: 13px; line-height: 16px; color: var(--p-muted); }
.tnf__row { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: center; gap: 12px;
  padding: 8px 0; font-size: 13px; line-height: 17px; color: #3d4247;
  border-top: 1px solid color-mix(in oklab, var(--p-ink) 7%, transparent); }
.tnf__row:first-of-type { border-top: 0; }
.tnf__row b { font-weight: 500; color: var(--p-ink); }
.tnf__row .num, .tnf__row .tnf__v { font-family: var(--font-mono); font-variant-numeric: tabular-nums; color: var(--p-ink); }
.tnf__row.is-fee { background: color-mix(in oklab, var(--p-accent) 7%, transparent); }
.tnf__row.is-fee .tnf__v { color: var(--p-accent); }
.tnf__chip { display: inline-flex; align-items: center; height: 20px; padding: 0 7px; border-radius: 5px; font-size: 13px;
  font-weight: 500; line-height: 20px; white-space: nowrap; color: var(--p-muted);
  box-shadow: inset 0 0 0 1px color-mix(in oklab, var(--p-ink) 14%, transparent); }
.tnf__chip.is-loss { color: #a3271b; background: #f9ebe9; box-shadow: inset 0 0 0 1px #eccfcb; }
/* the twin chart: the manager's line above the passive twin's, no numbers */
.tnf__chart { position: relative; height: 92px; margin: 6px 0 2px; }
.tnf__chart svg { position: absolute; inset: 0; width: 100%; height: 100%; }
.tnf__key { display: flex; gap: 16px; padding-top: 8px; border-top: 1px solid color-mix(in oklab, var(--p-ink) 7%, transparent); }
.tnf__key span { display: inline-flex; align-items: center; gap: 6px; font-size: 13px; line-height: 16px; color: #3d4247; }
.tnf__key i { width: 14px; height: 2px; border-radius: 1px; background: var(--p-muted); flex: none; }
.tnf__key .is-mgr i { background: var(--p-accent); }
.tnf__key .is-mgr { color: var(--p-ink); }

/* ── #league: the weight donut ─────────────────────────────────────────────────────────── */
#league .frame--split { --ratio: 78%; }
.tnd { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; gap: 32px; padding: 24px; }
.tnd svg { width: min(58%, 300px); flex: none; }
.tnd__c circle { fill: none; stroke-width: 22; }
.tnd__c .is-a { stroke: var(--p-accent); }
.tnd__c .is-b { stroke: color-mix(in oklab, var(--p-ink) 34%, var(--p-bg)); }
.tnd__c .is-c { stroke: color-mix(in oklab, var(--p-ink) 14%, var(--p-bg)); }
.tnd__ctr { position: absolute; inset: 0; display: grid; place-content: center; text-align: center; pointer-events: none; }
.tnd__ctr b { font-size: 13px; font-weight: 500; line-height: 18px; color: var(--p-ink); }
.tnd__ctr small { display: block; margin-top: 2px; font-size: 13px; line-height: 16px; color: var(--p-muted); }
.tnd__key { display: grid; gap: 12px; }
.tnd__key div { display: grid; gap: 2px; }
.tnd__key dt { font-size: 13px; font-weight: 500; line-height: 17px; color: var(--p-ink); display: flex; align-items: center; gap: 8px; }
.tnd__key dt i { width: 9px; height: 9px; border-radius: 2px; flex: none; }
.tnd__key .is-a i { background: var(--p-accent); }
.tnd__key .is-b i { background: color-mix(in oklab, var(--p-ink) 34%, var(--p-bg)); }
.tnd__key .is-c i { background: color-mix(in oklab, var(--p-ink) 14%, var(--p-bg)); }
.tnd__key dd { margin: 0; font-size: 13px; line-height: 16px; color: var(--p-muted); font-family: var(--font-mono); }
@media (max-width: 639px) { .tnd { flex-direction: column; gap: 20px; } .tnd svg { width: 200px; } .tnd__ctr { display: none; } }

/* ── #rules: the dealt moment's statement size + the open FAQ ──────────────────────────── */
#rules .mo-la__type { font-size: clamp(40px, 5.1vw, 70px); max-width: 15ch; margin-top: var(--s-6); }
#rules .faq { display: grid; row-gap: var(--s-6); }
#rules .faq__item { padding-top: var(--s-4); border-top: 1px solid var(--line); }
#rules .faq__item h3 { margin: 0 0 var(--s-2); font-size: var(--t-lead); line-height: 1.3; font-weight: 500; }
#rules .faq__item p { margin: 0; font-size: var(--t-body); line-height: 1.55; color: var(--c-text, color-mix(in oklab, var(--ink) 84%, var(--bg))); }
#rules .statement { margin-bottom: var(--s-7); }
@media (max-width: 1023px) { #rules .faq { grid-template-columns: minmax(0, 1fr); } }

/* the phone: the shell keeps its 118px; stacked sections that need it grow */
@media (max-width: 639px) {
  #top > .tn { --padt: 72px; }
  #top > .tn.tn-hero { padding-top: 16px; }
}
`;

/* the hero's small result card, rendered as opaque HTML: layout.js owns it once it runs (its rows
   arrive in steps and its pause disc is appended), so React never diffs inside it */
const noteCardHtml = `
  <div class="d-card__row tnf__head" style="margin-bottom:0;padding-bottom:8px;border-bottom:0">
    <b>Settle · epoch 48</b>
    <span class="tnf__chip" data-step="" data-step-at="4">Settled</span>
  </div>
  <div class="tnc__row" data-step=""><i>1</i><span>observation written · <b>epoch 48</b></span></div>
  <div class="tnc__row" data-step=""><i>2</i><span><b>high-water mark</b> cleared</span></div>
  <div class="tnc__row is-fee" data-step=""><i>3</i><span>Fee crystallized · <b>2,000 bps</b></span></div>
`;

/* the hero's guard line: the entrance and the moment loader both wait for their scripts;
   the 700ms / 2500ms marks hand the page back if either is late. The kit's own scripts mount
   once the window has loaded and a beat has passed, clear of React's hydration of this tree
   (which in dev can outlast the load event); a watchdog re-draws the diagram if a hydration
   recovery ever replaced it */
const guardScript = `document.documentElement.classList.add('m-enter','mo-js');setTimeout(function(){document.documentElement.classList.add('m-enter-done')},700);setTimeout(function(){document.documentElement.classList.add('mo-safe')},2500);window.addEventListener('load',function(){setTimeout(function(){['/assets/layout/layout.js','/assets/diagrams/mount.js'].forEach(function(src){var s=document.createElement('script');s.type='module';s.src=src;document.body.appendChild(s);});setTimeout(function(){if(document.querySelector('.dg')&&!document.querySelector('.dg .dg-svg')&&window.TPDiagram){window.TPDiagram.auto(document);}},2000);},1200);});`;

const diagramSpec = {
  layout: 'timeline',
  size: 'band',
  steps: [
    { label: 'Tenure hook', kind: 'core', icon: 'ui:anchor' },
    { label: 'Register', sub: 'shadow · bond', icon: 'ui:notebook-pen' },
    { label: 'Bond', sub: 'seeded', icon: 'ui:lock' },
    { label: 'Settle', sub: 'funded · epoch', icon: 'ui:circle-check' },
  ],
};

/* the kit's grid-start classes, built so Tailwind's scanner never sees the literal token (its own
   start-N utility would set inset-inline-start and shove the column off its grid line) */
const col = (n: number) => 'start-' + n;

/* the demo book (web/lib/world.ts, the Sepolia pool) — the only figures on this page */
const desk = {
  pool: 'WETH / USDC',
  fee: '0.30%',
  epoch: 48,
  epochLength: 600,
  strategies: [
    { name: 'DEFAULT', stage: 'Funded', evidence: '1.8', aum: '80,000', weight: '4,000' },
    { name: 'VolBand · k=3', stage: 'Funded', evidence: '2.1', aum: '42,000', weight: '3,500' },
    { name: 'VolBand · wide', stage: 'Funded', evidence: '1.6', aum: '21,000', weight: '2,500' },
    { name: 'Seeded · patient', stage: 'Seeded', evidence: '1.7', aum: '4,200' },
    { name: 'Shadow · tight', stage: 'Shadow', evidence: '1.1', aum: '10,000' },
  ],
};

/* the strategy list: the pool head, then the five strategies (all figures from the demo book) */
function DeskList() {
  return (
    <div className="tnw__side" aria-hidden="true">
      <div className="tnw__pool">
        <b>{desk.pool}</b>
        <small>
          base fee <span className="num">{desk.fee}</span> · epoch{' '}
          <span className="num">{desk.epoch}</span> of{' '}
          <span className="num">{desk.epochLength}</span> blocks
        </small>
      </div>
      {desk.strategies.map((s) => (
        <div key={s.name} className={`tnw__row${s.name === 'VolBand · k=3' ? ' is-sel' : ''}`}>
          <div>
            <span className="tnw__name">{s.name}</span>
            <small>
              <span className="num">{s.aum}</span> USDC · ev{' '}
              <span className="num">{s.evidence}</span>
              {s.weight ? (
                <>
                  {' '}
                  · <span className="num">{s.weight}</span> bps
                </>
              ) : null}
            </small>
          </div>
          <span className={`tnw__st is-${s.stage.toLowerCase()}`}>{s.stage}</span>
        </div>
      ))}
      <div className="tnw__counts">
        Funded <span className="num">3</span> · Seeded <span className="num">1</span> · Shadow{' '}
        <span className="num">1</span>
      </div>
    </div>
  );
}

/* the open strategy's stats; full adds the config rows the app frame shows */
function DeskStats({ full = false }: { full?: boolean }) {
  return (
    <div className="tnw__main" aria-hidden="true">
      <div className="tnw__sh">
        <b>VolBand · k=3</b>
        <span className="tnw__st is-funded">Funded</span>
      </div>
      <dl>
        <div className="tns">
          <dt>Evidence</dt>
          <dd className="num">
            2.1 <small>/ 1.5 required</small>
          </dd>
          <div className="tns__meter">
            <i style={{ width: '100%' }} />
          </div>
        </div>
        <div className="tns">
          <dt>Max drawdown</dt>
          <dd className="num">
            180 bps <small>/ 400 limit</small>
          </dd>
          <div className="tns__meter">
            <i style={{ width: '45%' }} />
          </div>
        </div>
        <div className="tns">
          <dt>Consistency</dt>
          <dd className="num">
            6,400 bps <small>/ 5,500 needs</small>
          </dd>
          <div className="tns__meter">
            <i style={{ width: '88%' }} />
          </div>
        </div>
        <div className="tns">
          <dt>Performance fee</dt>
          <dd className="num">2,000 bps</dd>
        </div>
        <div className="tns">
          <dt>League weight</dt>
          <dd className="num">3,500 bps</dd>
        </div>
        <div className="tns">
          <dt>Range</dt>
          <dd className="num">
            −201,000 <small>/ −199,800 ticks</small>
          </dd>
        </div>
        {full ? (
          <>
            <div className="tns">
              <dt>Observations</dt>
              <dd className="num">
                30 <small>/ 12 required</small>
              </dd>
            </div>
            <div className="tns">
              <dt>Kill drawdown</dt>
              <dd className="num">600 bps</dd>
            </div>
            <div className="tns">
              <dt>Manager bond</dt>
              <dd className="num">1,000 shares</dd>
            </div>
            <div className="tns">
              <dt>Manager · operator</dt>
              <dd className="num">
                0x2222 <small>/ 0x3333</small>
              </dd>
            </div>
          </>
        ) : null}
      </dl>
    </div>
  );
}

export default function Home() {
  const sepolia = deployments[11155111];

  return (
    <>
      <script dangerouslySetInnerHTML={{ __html: guardScript }} />
      <link rel="modulepreload" href="/assets/moments/moments.js" />
      <link rel="modulepreload" href="/assets/moments/lib.js" />
      <link rel="modulepreload" href="/assets/moments/letters-assemble/moment.js" />
      {/* the kit CSS the fragments and the diagram card need (the starter's per-fragment lines),
          hoisted with precedence so they land in the head after the kit's own stylesheets */}
      <link rel="stylesheet" href="/assets/ui/base.css" precedence="tn-kit" />
      <link rel="stylesheet" href="/assets/ui/notify/fragment.css" precedence="tn-kit" />
      <link rel="stylesheet" href="/assets/diagrams/diagram.css" precedence="tn-kit" />
      <style dangerouslySetInnerHTML={{ __html: pageCss }} />

      <main id="top">
        {/* 1 · hero — the collage: the desk window cut by the lit frame, one result card that loops */}
        <section
          className="hero hero--collage tn tn-hero bg-field"
          data-enter
          aria-labelledby="hero-h"
          suppressHydrationWarning
        >
          <div className="wrap">
            <div className="hero-text grid hero__grid">
              <div className="hero__text span-5">
                <h1 id="hero-h">A prop firm for liquidity providers</h1>
                <p className="hero__lead">
                  Managers run shadow books on live Uniswap v4 flow, earn depositor capital by
                  beating a passive twin, and are paid only above the high-water mark.
                </p>
                <div className="btn-row">
                  <Link className="btn btn--primary" href="/pools">
                    Browse pools
                    <svg className="m-arrow" viewBox="0 0 12 12" aria-hidden="true">
                      <path className="m-arrow__stem" d="M1 6h8" />
                      <path className="m-arrow__head" d="M4.5 2.5 8 6l-3.5 3.5" />
                    </svg>
                  </Link>
                  {sepolia?.defaultPoolId ? (
                    <Link className="btn btn--secondary" href={`/pool/${sepolia.defaultPoolId}`}>
                      Open the Sepolia pool
                    </Link>
                  ) : null}
                </div>
                <p className="hero__proof t-small muted">
                  Live on Ethereum Sepolia · hook <span className="num">0x58bE…28c0</span> ·
                  unaudited
                </p>
              </div>
              <div
                className={`hero__art span-6 ${col(7)}`}
                role="img"
                aria-label="Tenure's strategy desk: the WETH / USDC pool's five strategies beside VolBand · k=3's evidence, drawdown and consistency, and its epoch-48 settle"
              >
                <div className="ly-piece ly-piece--main">
                  <div className="tnw">
                    <div className="tnw__bar">
                      <svg className="ui-brand" viewBox="0 0 24 24" aria-hidden="true">
                        <circle
                          cx="12"
                          cy="12"
                          r="8"
                          fill="none"
                          stroke="currentColor"
                          strokeWidth="3.5"
                        />
                      </svg>
                      <span>
                        Tenure · <b>{desk.pool}</b> · strategy desk
                      </span>
                    </div>
                    <div className="tnw__body">
                      <DeskList />
                      <DeskStats />
                    </div>
                  </div>
                </div>
                <div
                  className="ly-piece ly-piece--note tnc"
                  data-ly-steps="700"
                  suppressHydrationWarning
                  dangerouslySetInnerHTML={{ __html: noteCardHtml }}
                />
              </div>
            </div>
          </div>
        </section>

        {/* 2 · #pools-window — the app frame: the product whole, once */}
        <section className="section tn" id="pools-window" aria-labelledby="desk-h">
          <div className="wrap">
            <div className="grid grid--top">
              <div className="section-head span-5">
                <h2 id="desk-h">Pools and strategies</h2>
              </div>
              <p className={`t-lead span-6 ${col(7)}`}>
                Every pool, strategy and epoch observation on one screen: valuation, realized
                volatility, and the ladder each manager sits on.
              </p>
            </div>
            <div
              className="ui app fill"
              role="img"
              aria-label="The strategy desk: the pool's five strategies on the left, VolBand · k=3 open on the right with evidence 2.1 against 1.5 required, max drawdown 180 bps against a 400 limit, consistency 6,400 against 5,500 bps, a 2,000 bps fee, a 3,500 bps league weight and a range of −201,000 to −199,800 ticks"
            >
              <div className="app__pane app__pane--list">
                <div className="ui ui-panel tnw">
                  <div className="tnw__bar">
                    <svg className="ui-brand" viewBox="0 0 24 24" aria-hidden="true">
                      <circle
                        cx="12"
                        cy="12"
                        r="8"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="3.5"
                      />
                    </svg>
                    <span>
                      Tenure · <b>{desk.pool}</b> · strategy desk
                    </span>
                  </div>
                  <div className="tnw__body tnw__body--list">
                    <DeskList />
                  </div>
                </div>
              </div>
              <div className="app__pane app__pane--open">
                <div className="ui ui-panel tnw">
                  <div className="tnw__body tnw__body--open">
                    <DeskStats full />
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* 3 · #ladder — split text-left, the timeline diagram, three steps */}
        <section className="section tn" id="ladder" aria-labelledby="ladder-h">
          <div className="wrap">
            <div className="grid grid--top">
              <div className="section-head span-5">
                <h2 id="ladder-h">The shadow-to-funded ladder</h2>
                <p>
                  A manager registers a shadow book on a refundable bond, proves it on live flow,
                  then posts a bond to hold depositor capital.
                </p>
              </div>
              <div className={`frame frame--split span-6 ${col(7)}`}>
                <div
                  className="dg"
                  data-diagram=""
                  suppressHydrationWarning
                  dangerouslySetInnerHTML={{
                    __html: `<script type="application/json">${JSON.stringify(diagramSpec)}</script>`,
                  }}
                />
              </div>
            </div>
            <div className="grid">
              <article className="card card--row span-4">
                <span className="step-num" aria-hidden="true">
                  <svg
                    viewBox="0 0 24 24"
                    width="20"
                    height="20"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    aria-hidden="true"
                  >
                    <path d="M13.4 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7.4M2 6h4m-4 4h4m-4 4h4m-4 4h4" />
                    <path d="M21.378 5.626a1 1 0 1 0-3.004-3.004l-5.01 5.012a2 2 0 0 0-.506.854l-.837 2.87a.5.5 0 0 0 .62.62l2.87-.837a2 2 0 0 0 .854-.506z" />
                  </svg>
                </span>
                <h3>Shadow registration</h3>
                <p>
                  Virtual inventory and a 1-wei sensor per leg, scored on every swap the pool takes.
                </p>
              </article>
              <article className="card card--row span-4">
                <span className="step-num" aria-hidden="true">
                  <svg
                    viewBox="0 0 24 24"
                    width="20"
                    height="20"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    aria-hidden="true"
                  >
                    <rect width="18" height="11" x="3" y="11" rx="2" ry="2" />
                    <path d="M7 11V7a5 5 0 0 1 10 0v4" />
                  </svg>
                </span>
                <h3>Manager bond</h3>
                <p>
                  Seeded requires evidence, consistency and a drawdown ceiling; thresholds are set
                  per pool.
                </p>
              </article>
              <article className="card card--row span-4">
                <span className="step-num" aria-hidden="true">
                  <svg
                    viewBox="0 0 24 24"
                    width="20"
                    height="20"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    aria-hidden="true"
                  >
                    <circle cx="12" cy="12" r="10" />
                    <path d="m9 12l2 2l4-4" />
                  </svg>
                </span>
                <h3>Funded promotion</h3>
                <p>
                  The keeper writes one observation per epoch; funded strategies hold depositor
                  capital.
                </p>
              </article>
            </div>
          </div>
        </section>

        {/* 4 · #enforcement — four hooks as UI fragments, one loop in the group */}
        <section className="section tn" id="enforcement" aria-labelledby="enf-h">
          <div className="wrap">
            <div className="grid grid--top">
              <div className="section-head span-5">
                <h2 id="enf-h">Hook enforcement</h2>
              </div>
              <p className={`t-lead span-6 ${col(7)}`}>
                Liquidity is hook-owned. Freeze, slash and the high-water mark are contract calls,
                not policy.
              </p>
            </div>
            <div className="grid">
              <article className="card card--row card--open span-6">
                <h3>The high-water mark</h3>
                <p>A performance fee crystallizes in new shares only when R clears the mark.</p>
                <div className="panel">
                  <div className="stage">
                    <div
                      className="at-corner fit"
                      style={{
                        ['--fit-max' as string]: '420px',
                        ['--ax' as string]: '24px',
                        ['--ay' as string]: '28px',
                      }}
                      data-ui-still
                    >
                      <div className="ui ui-panel tnf" aria-hidden="true">
                        <div className="tnf__head">
                          <b>VolBand · k=3 · settle</b>
                          <span>epoch 48</span>
                        </div>
                        <div className="tnf__row">
                          <span>Performance fee</span>
                          <span className="tnf__v num">2,000 bps</span>
                        </div>
                        <div className="tnf__row is-fee">
                          <b>Crystallized in new shares</b>
                          <span className="tnf__chip">above the mark</span>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </article>
              <article className="card card--row card--open span-6">
                <h3>Strategy freeze</h3>
                <p>A kill revokes the operator and reshapes liquidity to the pool DEFAULT.</p>
                <div className="panel">
                  <div className="stage stage--fade-b">
                    <div
                      className="at-rise fit"
                      style={{
                        ['--fit-max' as string]: '380px',
                        ['--ax' as string]: 'max(24px, 50% - 190px)',
                        ['--ay' as string]: '24px',
                      }}
                      data-ui-loop
                    >
                      <div
                        className="ui ui-panel ui-notify"
                        data-ui="notify"
                        aria-hidden="true"
                        suppressHydrationWarning
                      >
                        <ul className="ui-notify__list" data-notify-list>
                          <li className="ui-note">
                            <span className="ui-note__ico">
                              <svg className="ui-icon" viewBox="0 0 16 16">
                                <path d="M8 2.5 13.5 13h-11z" />
                                <path d="M8 7v3" />
                              </svg>
                            </span>
                            <span className="ui-note__text">
                              <span className="ui-note__title">
                                Drawdown past 600 bps
                                <time>epoch 48</time>
                              </span>
                              <span className="ui-note__body">Shadow · tight · kill rule</span>
                            </span>
                          </li>
                          <li className="ui-note">
                            <span className="ui-note__ico">
                              <svg className="ui-icon" viewBox="0 0 16 16">
                                <circle cx="8" cy="8" r="5.5" />
                                <path d="M5.5 8h5" />
                              </svg>
                            </span>
                            <span className="ui-note__text">
                              <span className="ui-note__title">
                                Operator revoked
                                <time>frozen</time>
                              </span>
                              <span className="ui-note__body">
                                Shadow · tight can no longer trade
                              </span>
                            </span>
                          </li>
                          <li className="ui-note">
                            <span className="ui-note__ico">
                              <svg className="ui-icon" viewBox="0 0 16 16">
                                <path d="m3.5 8.4 2.8 2.8 6.2-6.4" />
                              </svg>
                            </span>
                            <span className="ui-note__text">
                              <span className="ui-note__title">
                                Liquidity reshaped
                                <time>DEFAULT</time>
                              </span>
                              <span className="ui-note__body">
                                The pool's own range takes the capital
                              </span>
                            </span>
                          </li>
                        </ul>
                      </div>
                    </div>
                  </div>
                </div>
              </article>
              <article className="card card--row card--open span-6">
                <h3>Bond slash</h3>
                <p>A kill that sets the slash flag burns bonded shares once.</p>
                <div className="panel">
                  <div className="stage">
                    <div
                      className="at-right to-edge"
                      style={{ ['--ax' as string]: '24px', ['--ay' as string]: '24px' }}
                      data-ui-still
                    >
                      <div className="ui ui-panel tnf" aria-hidden="true">
                        <div className="tnf__head">
                          <b>Manager bond</b>
                          <span className="num">1,000 shares</span>
                        </div>
                        <div className="tnf__row">
                          <span>Kill sets the slash flag</span>
                          <span className="tnf__chip is-loss">slash</span>
                        </div>
                        <div className="tnf__row">
                          <b>Bonded shares burned</b>
                          <span className="tnf__chip">once</span>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </article>
              <article className="card card--row card--open span-6">
                <h3>The passive twin</h3>
                <p>Capital goes only to managers who beat a passive twin on the same flow.</p>
                <div className="panel">
                  <div className="stage">
                    <div
                      className="at-corner fit"
                      style={{
                        ['--fit-max' as string]: '420px',
                        ['--ax' as string]: '24px',
                        ['--ay' as string]: '28px',
                      }}
                      data-ui-still
                    >
                      <div className="ui ui-panel tnf" aria-hidden="true">
                        <div className="tnf__head">
                          <b>VolBand · k=3</b>
                          <span>vs the passive twin</span>
                        </div>
                        <div className="tnf__chart">
                          <svg viewBox="0 0 320 92" preserveAspectRatio="none" aria-hidden="true">
                            <path
                              d="M0 62 C 40 60, 70 66, 110 58 S 180 48, 230 44 S 290 38, 320 30"
                              fill="none"
                              strokeWidth="2"
                              style={{
                                stroke: 'color-mix(in oklab, var(--p-ink) 34%, var(--p-bg))',
                              }}
                            />
                            <path
                              d="M0 50 C 40 46, 70 52, 110 40 S 180 28, 230 20 S 290 12, 320 6"
                              fill="none"
                              strokeWidth="2.5"
                              style={{ stroke: 'var(--p-accent)' }}
                            />
                          </svg>
                        </div>
                        <div className="tnf__key">
                          <span className="is-mgr">
                            <i /> manager
                          </span>
                          <span>
                            <i /> passive twin
                          </span>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </article>
            </div>
          </div>
        </section>

        {/* 5 · #league — the League's weights, one donut */}
        <section className="section tn" id="league" aria-labelledby="league-h">
          <div className="wrap">
            <div className="grid grid--top">
              <div className="section-head span-5">
                <h2 id="league-h">League of funded strategies</h2>
                <p>
                  Depositors hold League shares: funded strategies at capped evidence weights,
                  rebalanced by the hook without a swap.
                </p>
                <p>
                  <a className="link" href="#pools-window">
                    See the strategy desk
                  </a>
                </p>
              </div>
              <div
                className={`frame frame--split span-6 ${col(7)}`}
                role="img"
                aria-label="The League's weights: DEFAULT at 4,000 bps, VolBand · k=3 at 3,500 bps and VolBand · wide at 2,500 bps, capped at 4,000 bps"
              >
                <div className="tnd">
                  <svg viewBox="0 0 120 120" aria-hidden="true">
                    <g className="tnd__c" transform="rotate(-90 60 60)">
                      {/* 40 / 35 / 25 of the League: 4,000 + 3,500 + 2,500 bps */}
                      <circle
                        className="is-a"
                        cx="60"
                        cy="60"
                        r="46"
                        strokeDasharray="115.2 172.8"
                      />
                      <circle
                        className="is-b"
                        cx="60"
                        cy="60"
                        r="46"
                        strokeDasharray="100.8 172.8"
                        strokeDashoffset="-115.2"
                      />
                      <circle
                        className="is-c"
                        cx="60"
                        cy="60"
                        r="46"
                        strokeDasharray="72 172.8"
                        strokeDashoffset="-216"
                      />
                    </g>
                  </svg>
                  <div className="tnd__ctr">
                    <b>League</b>
                    <small className="num">cap 4,000 bps</small>
                  </div>
                  <dl className="tnd__key">
                    <div>
                      <dt className="is-a">
                        <i /> DEFAULT
                      </dt>
                      <dd>4,000 bps</dd>
                    </div>
                    <div>
                      <dt className="is-b">
                        <i /> VolBand · k=3
                      </dt>
                      <dd>3,500 bps</dd>
                    </div>
                    <div>
                      <dt className="is-c">
                        <i /> VolBand · wide
                      </dt>
                      <dd>2,500 bps</dd>
                    </div>
                  </dl>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* 6 · #rules — the dealt moment and the FAQ, answers open */}
        <section
          className="section tn"
          id="rules"
          data-moment="letters-assemble"
          data-moment-opts='{"heading": ".mo-la__type"}'
          aria-labelledby="rules-h"
        >
          <div className="wrap">
            <div className="section-head">
              <h2 id="rules-h">Pool rules</h2>
            </div>
            <div className="statement">
              <p
                className="mo-la__type"
                suppressHydrationWarning
                dangerouslySetInnerHTML={{ __html: 'Paid above the high-water mark' }}
              />
            </div>
            <div className="faq grid">
              <div className="faq__item span-6">
                <h3>How does a manager earn capital?</h3>
                <p>
                  A shadow book is scored on live pool flow. Beating the passive twin with the
                  required evidence and consistency promotes it to seeded; settling epochs promotes
                  it to funded.
                </p>
              </div>
              <div className={`faq__item span-6 ${col(7)}`}>
                <h3>What does a depositor hold?</h3>
                <p>
                  League shares: the funded strategies of the pool at capped evidence weights,
                  rebalanced without a swap.
                </p>
              </div>
              <div className="faq__item span-6">
                <h3>What happens when a strategy fails?</h3>
                <p>
                  A kill freezes it, reshapes its liquidity to the pool default, and burns part of
                  the manager's bonded shares.
                </p>
              </div>
              <div className={`faq__item span-6 ${col(7)}`}>
                <h3>Is this audited?</h3>
                <p>
                  No. Tenure runs on Ethereum Sepolia with mock tokens, and the hook is unaudited.
                </p>
              </div>
            </div>
            <p className="faq-cta">
              <a className="link" href="#pools-window">
                See the pools
              </a>
            </p>
          </div>
        </section>
      </main>

      {/* 7 · footer.closing — close-type on the dealt halo, then the dark footer row */}
      <footer
        className="footer closing footer--dark ground-inverse tn tn-foot"
        aria-labelledby="close-h"
      >
        <div className="wrap">
          <div className="closing__cta close--type">
            <div className="section-head">
              <h2 id="close-h">Browse the pools on Sepolia.</h2>
            </div>
            <Link className="btn btn--primary btn--xl btn--wide" href="/pools">
              Browse pools
              <svg className="m-arrow" viewBox="0 0 12 12" aria-hidden="true">
                <path className="m-arrow__stem" d="M1 6h8" />
                <path className="m-arrow__head" d="M4.5 2.5 8 6l-3.5 3.5" />
              </svg>
            </Link>
          </div>
          <div className="closing__links">
            <div className="grid">
              <div className="span-6 stack-4">
                <span className="footer__mark">
                  <span className="mark" data-mark="ring" aria-hidden="true" />
                  Tenure
                </span>
                <p className="footer__lede">A prop firm for liquidity providers.</p>
              </div>
              <div className={`span-6 ${col(7)} footer__col`}>
                <h3>App</h3>
                <ul>
                  <li>
                    <Link href="/pools">Pools</Link>
                  </li>
                  <li>
                    <Link href="/manage">Manage</Link>
                  </li>
                  <li>
                    <Link href="/rules">Rules</Link>
                  </li>
                  <li>
                    <Link href="/admin">Admin</Link>
                  </li>
                </ul>
              </div>
            </div>
            <div className="footer__legal">
              <span>Tenure · 2026</span>
              <span>Product names and logos are trademarks of their owners</span>
            </div>
          </div>
        </div>
      </footer>
    </>
  );
}
