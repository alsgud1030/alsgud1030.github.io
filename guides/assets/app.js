/* =========================================================================
   2027 요양·생활 계산기 — 공통 스크립트
   - 숫자 포맷/입력 처리, 칩(세그먼트) 그룹, 계산 실행 바인딩만 담당합니다.
   - 각 페이지의 계산식은 페이지 안 <script>의 calc() 에 있습니다.
   ========================================================================= */
(function () {
  'use strict';

  var W = function (n) {
    if (!isFinite(n)) return '0';
    return Math.round(n).toLocaleString('ko-KR');
  };
  var W1 = function (n) {
    if (!isFinite(n)) return '0';
    return (Math.round(n * 10) / 10).toLocaleString('ko-KR');
  };
  var N = function (id) {
    var el = document.getElementById(id);
    if (!el) return 0;
    var v = parseFloat(String(el.value).replace(/[^0-9.\-]/g, ''));
    return isFinite(v) ? v : 0;
  };
  var V = function (id) {
    var el = document.getElementById(id);
    return el ? el.value : '';
  };
  var T = function (id, v) {
    var el = document.getElementById(id);
    if (el) el.textContent = v;
  };
  var TH = function (id, v) {
    var el = document.getElementById(id);
    if (el) el.innerHTML = v;
  };
  var clamp = function (v, lo, hi) { return Math.min(hi, Math.max(lo, v)); };

  /* 칩 그룹: <div class="chips" data-group="grade"><button class="chip" data-v="1"> */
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

  /* 모든 입력이 바뀌면 다시 계산 */
  function init(calc, opts) {
    opts = opts || {};
    var run = function () {
      try { calc(); } catch (err) { /* 계산식 오류가 페이지 전체를 멈추지 않게 */ }
    };
    var scope = opts.scope ? document.querySelector(opts.scope) : document;
    if (!scope) scope = document;
    scope.addEventListener('input', run);
    scope.addEventListener('change', run);
    document.addEventListener('DOMContentLoaded', run);
    if (document.readyState !== 'loading') run();
    window.__calc = calc;
    return run;
  }

  window.W = W; window.W1 = W1; window.N = N; window.V = V; window.T = T; window.TH = TH;
  window.clamp = clamp; window.group = group; window.initCalc = init;
})();

/* =========================================================================
   /finance/ 추가 도우미 — 금융 계산에 자주 쓰는 함수만 더합니다.
   ========================================================================= */
(function () {
  'use strict';
  /* 원 단위 포맷 (정수) */
  var num = function (n, d) {
    if (!isFinite(n)) n = 0;
    var k = Math.pow(10, d == null ? 0 : d);
    return (Math.round(n * k) / k).toLocaleString('ko-KR', {
      minimumFractionDigits: d == null ? 0 : d,
      maximumFractionDigits: d == null ? 0 : d
    });
  };
  /* 퍼센트 표기 */
  var pct = function (n, d) {
    if (!isFinite(n)) n = 0;
    var k = Math.pow(10, d == null ? 2 : d);
    return (Math.round(n * k) / k).toFixed(d == null ? 2 : d) + '%';
  };
  /* 원리금균등 월 상환액 (원, 이자율 월단위) */
  var pmt = function (P, i, n) {
    if (n <= 0) return 0;
    if (Math.abs(i) < 1e-12) return P / n;
    return P * i / (1 - Math.pow(1 + i, -n));
  };
  /* 같은 조건의 현재가치(대출 한도) */
  var pv = function (A, i, n) {
    if (n <= 0) return 0;
    if (Math.abs(i) < 1e-12) return A * n;
    return A * (1 - Math.pow(1 + i, -n)) / i;
  };
  /* 초과분만 남기는 헬퍼 */
  var over = function (v, base) { return Math.max(0, v - base); };
  window.num = num; window.pct = pct; window.pmt = pmt; window.pv = pv; window.over = over;
})();
