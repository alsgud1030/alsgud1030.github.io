/* =========================================================================
   /en/ — shared helpers for the English money tools
   - number/currency formatting, input reading, chip groups, calc binding
   - 2027 federal tax tables (IRS Rev. Proc. 2026-35) in one place
   Each page keeps its own calc() in an inline <script>.
   ========================================================================= */
(function () {
  'use strict';

  var num = function (n, d) {
    if (!isFinite(n)) n = 0;
    var k = Math.pow(10, d == null ? 0 : d);
    return (Math.round(n * k) / k).toLocaleString('en-US', {
      minimumFractionDigits: d == null ? 0 : d,
      maximumFractionDigits: d == null ? 0 : d
    });
  };
  var usd = function (n, d) {
    var v = isFinite(n) ? n : 0;
    return (v < 0 ? '-$' : '$') + num(Math.abs(v), d == null ? 0 : d);
  };
  var pct = function (n, d) {
    if (!isFinite(n)) n = 0;
    return (Math.round(n * Math.pow(10, d == null ? 2 : d)) / Math.pow(10, d == null ? 2 : d)).toFixed(d == null ? 2 : d) + '%';
  };
  var N = function (id) {
    var el = document.getElementById(id);
    if (!el) return 0;
    var v = parseFloat(String(el.value).replace(/[^0-9.\-]/g, ''));
    return isFinite(v) ? v : 0;
  };
  var S = function (id) {
    var el = document.getElementById(id);
    return el ? String(el.value) : '';
  };
  var T = function (id, v) {
    var el = document.getElementById(id);
    if (el) el.textContent = v;
  };
  var clamp = function (v, lo, hi) { return Math.min(hi, Math.max(lo, v)); };

  /* annuity / loan helpers */
  var pmt = function (P, i, n) {          /* level payment */
    if (n <= 0) return 0;
    if (Math.abs(i) < 1e-12) return P / n;
    return P * i / (1 - Math.pow(1 + i, -n));
  };
  var pv = function (A, i, n) {           /* present value of a level payment */
    if (n <= 0) return 0;
    if (Math.abs(i) < 1e-12) return A * n;
    return A * (1 - Math.pow(1 + i, -n)) / i;
  };
  var fv = function (lump, i, n) {         /* future value of one lump sum */
    return lump * Math.pow(1 + i, n);
  };
  var fvAnnuity = function (pmtAmt, i, n) { /* end-of-year deposits */
    if (n <= 0) return 0;
    if (Math.abs(i) < 1e-12) return pmtAmt * n;
    return pmtAmt * (Math.pow(1 + i, n) - 1) / i;
  };

  /* chip groups: <div class="chips" data-group="status"><button class="chip" data-v="single"> */
  function group(name, onChange) {
    var root = document.querySelector('.chips[data-group="' + name + '"]');
    if (!root) return function () { return ''; };
    var get = function () {
      var on = root.querySelector('[aria-pressed="true"]');
      return on ? on.getAttribute('data-v') : '';
    };
    root.addEventListener('click', function (e) {
      var b = e.target.closest ? e.target.closest('.chip') : null;
      if (!b || !root.contains(b)) return;
      Array.prototype.forEach.call(root.querySelectorAll('.chip'), function (x) {
        x.setAttribute('aria-pressed', x === b ? 'true' : 'false');
      });
      if (onChange) onChange(get());
    });
    return get;
  }

  function init(calc, opts) {
    opts = opts || {};
    var run = function () { try { calc(); } catch (err) { /* keep the page alive */ } };
    var scope = opts.scope ? document.querySelector(opts.scope) : document;
    if (!scope) scope = document;
    scope.addEventListener('input', run);
    scope.addEventListener('change', run);
    document.addEventListener('DOMContentLoaded', run);
    if (document.readyState !== 'loading') run();
    window.__calc = calc;
    return run;
  }

  /* ---------------------------------------------------------------- 2027 tax data
     Source: IRS Rev. Proc. 2026-35 (tax year 2027), IR-2026-133 and IR-2026-136.
     [upper bound of the bracket, rate] */
  var BR27 = {
    single: [[12800, .10], [52025, .12], [109125, .22], [208325, .24], [264550, .32], [661375, .35], [Infinity, .37]],
    mfj:    [[25600, .10], [104050, .12], [218250, .22], [416650, .24], [529100, .32], [793650, .35], [Infinity, .37]],
    hoh:    [[18250, .10], [69650, .12], [109100, .22], [208300, .24], [264550, .32], [661350, .35], [Infinity, .37]]
  };
  var STD27 = { single: 16600, mfj: 33200, hoh: 24925 };
  /* long-term gains: [top of 0% band, top of 15% band] on taxable income */
  var CG27 = { single: [51050, 563200], mfj: [102100, 633600], hoh: [68350, 598400] };
  /* Net investment income tax thresholds (not indexed) */
  var NIIT = { single: 200000, mfj: 250000, hoh: 200000 };
  var SSWB27 = 192300;   /* Social Security taxable maximum, 2027 */

  function taxB(x, brackets) {
    var tax = 0, prev = 0;
    for (var k = 0; k < brackets.length; k++) {
      var top = brackets[k][0], rate = brackets[k][1];
      if (x > prev) tax += (Math.min(x, top) - prev) * rate;
      prev = top;
      if (x <= top) break;
    }
    return Math.max(0, tax);
  }
  /* marginal rate on the next dollar of ordinary income */
  function margB(x, brackets) {
    for (var k = 0; k < brackets.length; k++) if (x <= brackets[k][0]) return brackets[k][1];
    return brackets[brackets.length - 1][1];
  }
  /* long-term capital gain tax, stacked on top of `base` ordinary taxable income */
  function ltcgTax(base, gain, status) {
    var band = CG27[status] || CG27.single;
    var g = Math.max(0, gain);
    var at0 = Math.max(0, Math.min(g, band[0] - base));
    var at15 = Math.max(0, Math.min(g - at0, band[1] - Math.max(base, band[0])));
    var at20 = Math.max(0, g - at0 - at15);
    return { tax: at0 * 0 + at15 * 0.15 + at20 * 0.20, at0: at0, at15: at15, at20: at20 };
  }
  /* self-employment tax on net SE earnings, 2027 */
  function seTax(netProfit, wages) {
    var base = Math.max(0, netProfit) * 0.9235;
    var ssBase = Math.max(0, SSWB27 - Math.max(0, wages || 0));
    var ss = Math.min(base, ssBase) * 0.124;
    var med = base * 0.029;
    return { ss: ss, med: med, base: base, total: ss + med };
  }


  /* §199A deduction with the W-2 wage limit (simplified linear phase-in).
     2027 thresholds: 24%-bracket ceilings. SSTB exclusions are not modelled. */
  var QBI27 = { single: 208325, mfj: 416650, hoh: 208300 };
  var QBI_RANGE = { single: 75000, mfj: 150000, hoh: 75000 };
  function qbiDeduction(qbi, w2, taxable, status) {
    var raw = Math.max(0, qbi) * 0.20;
    var thr = QBI27[status] || QBI27.single;
    var range = QBI_RANGE[status] || 75000;
    var cap = Math.max(0, taxable) * 0.20;
    var ded;
    if (taxable <= thr) {
      ded = raw;
    } else {
      var limited = Math.min(raw, Math.max(0, w2) * 0.50);
      if (taxable >= thr + range) {
        ded = limited;
      } else {
        var frac = (taxable - thr) / range;
        ded = raw - (raw - limited) * frac;
      }
    }
    return Math.max(0, Math.min(ded, cap));
  }

  window.num = num; window.usd = usd; window.pct = pct;
  window.N = N; window.S = S; window.T = T; window.clamp = clamp;
  window.pmt = pmt; window.pv = pv; window.fv = fv; window.fvAnnuity = fvAnnuity;
  window.group = group; window.initCalc = init;
  window.BR27 = BR27; window.STD27 = STD27; window.CG27 = CG27; window.NIIT = NIIT;
  window.SSWB27 = SSWB27;
  window.taxB = taxB; window.margB = margB; window.ltcgTax = ltcgTax; window.seTax = seTax;
  window.qbiDeduction = qbiDeduction; window.QBI27 = QBI27;
})();
