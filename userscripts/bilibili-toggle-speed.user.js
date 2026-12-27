// ==UserScript==
// @name         B站 方向键切换倍速（长按 → 2 秒锁定 3x，← 取消）
// @namespace    hermes.bilibili.toggle-speed
// @version      2.1
// @description  短按 → 仍是快进 5 秒；按住 → 0.25 秒起临时 2 倍速，满 2 秒后锁定 3 倍速并保持；按一下 ← 恢复 1 倍速。输入框/弹幕框里不生效。
// @match        https://www.bilibili.com/video/*
// @match        https://www.bilibili.com/bangumi/play/*
// @match        https://www.bilibili.com/list/*
// @match        https://www.bilibili.com/festival/*
// @match        https://www.bilibili.com/medialist/play/*
// @match        https://www.bilibili.com/cheese/play/*
// @run-at       document-start
// @grant        none
// @downloadURL  http://127.0.0.1:8787/bilibili-toggle-speed.user.js
// @updateURL    http://127.0.0.1:8787/bilibili-toggle-speed.user.js
// ==/UserScript==

(() => {
  'use strict';

  const SPEED = 3;              // 锁定后的倍速
  const HOLD_PREVIEW_MS = 250;  // 按住超过这么久，先临时 2x（模拟 B 站原生长按手感）
  const HOLD_LATCH_MS = 2000;   // 按住满 2 秒后锁定倍速
  const SEEK_STEP = 5;          // 短按 → 快进秒数（与 B 站原生一致）

  let latchTimer = null;
  let previewTimer = null;
  let rightDown = false;
  let rightDownAt = 0;
  let previewOn = false;
  let latchedEl = null;    // 当前被我们锁定加速的 video 元素
  let swallowLeft = false; // 取消加速的那次 ← 按住期间的重复事件也吞掉

  const isEditable = (el) => {
    if (!el || !(el instanceof Element)) return false;
    const tag = el.tagName;
    return tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || el.isContentEditable;
  };

  const getVideo = () => {
    let best = null, bestArea = -1;
    for (const v of document.querySelectorAll('video, bwp-video')) {
      if (typeof v.playbackRate !== 'number') continue;
      const r = v.getBoundingClientRect ? v.getBoundingClientRect() : { width: 0, height: 0 };
      const area = r.width * r.height;
      if (area > bestArea) { best = v; bestArea = area; }
    }
    return best;
  };

  const toast = (text) => {
    const old = document.getElementById('hermes-speed-toast');
    if (old) old.remove();
    const d = document.createElement('div');
    d.id = 'hermes-speed-toast';
    d.textContent = text;
    d.style.cssText = [
      'position:fixed', 'left:50%', 'top:12%', 'transform:translateX(-50%)',
      'padding:6px 14px', 'border-radius:16px', 'background:rgba(0,0,0,.72)',
      'color:#fff', 'font:600 16px/1.4 sans-serif', 'z-index:2147483647',
      'pointer-events:none', 'transition:opacity .3s', 'opacity:1'
    ].join(';');
    document.documentElement.appendChild(d);
    setTimeout(() => { d.style.opacity = '0'; }, 900);
    setTimeout(() => { d.remove(); }, 1300);
  };

  const clearTimers = () => {
    if (latchTimer) { clearTimeout(latchTimer); latchTimer = null; }
    if (previewTimer) { clearTimeout(previewTimer); previewTimer = null; }
  };

  // 播放器自己改了速度（比如用户在倍速菜单里选了别的）→ 认为锁定状态已结束
  document.addEventListener('ratechange', (e) => {
    if (e.target === latchedEl && Math.abs(e.target.playbackRate - SPEED) > 0.01) {
      latchedEl = null;
    }
  }, true);

  // 松开 →（或失焦）：短按 = 快进 5 秒；长按不足 2 秒 = 回 1x；已锁定 = 保持 3x
  const endRightHold = (e, cancelled) => {
    clearTimers();
    rightDown = false;
    const wasPreview = previewOn;
    previewOn = false;
    const held = Date.now() - rightDownAt;
    if (e) { e.preventDefault(); e.stopImmediatePropagation(); }
    const v = getVideo();
    if (!v) return;
    if (latchedEl === v) return;                  // 已锁定：保持 3x
    if (wasPreview) v.playbackRate = 1;           // 临时 2x 还原
    if (!cancelled && held < HOLD_PREVIEW_MS) {   // 短按：快进 5 秒
      const end = Number.isFinite(v.duration) ? v.duration : Infinity;
      v.currentTime = Math.min(end, v.currentTime + SEEK_STEP);
      toast('快进 ' + SEEK_STEP + ' 秒');
    }
  };

  window.addEventListener('keydown', (e) => {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    const v = getVideo();
    if (!v || isEditable(e.target) || isEditable(document.activeElement)) return;

    if (e.key === 'ArrowRight') {
      e.preventDefault();
      e.stopImmediatePropagation();
      if (e.repeat || rightDown) return;          // 按住时的自动重复不重置计时
      rightDown = true;
      rightDownAt = Date.now();
      previewOn = false;
      if (latchedEl === v) {                      // 已经锁定了：保持 3x
        if (Math.abs(v.playbackRate - SPEED) > 0.01) v.playbackRate = SPEED;
        return;
      }
      previewTimer = setTimeout(() => {
        previewTimer = null;
        const cur = getVideo();
        if (rightDown && cur && latchedEl !== cur) { cur.playbackRate = 2; previewOn = true; }
      }, HOLD_PREVIEW_MS);
      latchTimer = setTimeout(() => {
        latchTimer = null;
        if (!rightDown) return;
        const cur = getVideo();
        if (!cur) return;
        previewOn = false;
        latchedEl = cur;
        cur.playbackRate = SPEED;
        toast(SPEED.toFixed(1) + '× 保持中（← 取消）');
      }, HOLD_LATCH_MS);
    } else if (e.key === 'ArrowLeft') {
      if (latchedEl === v) {
        latchedEl = null;
        v.playbackRate = 1;
        swallowLeft = true;
        if (!e.repeat) toast('恢复 1.0×');
        e.preventDefault();
        e.stopImmediatePropagation();
      } else if (swallowLeft) {
        e.preventDefault();
        e.stopImmediatePropagation();
      }
    }
  }, true);

  window.addEventListener('keyup', (e) => {
    if (e.key === 'ArrowLeft') { swallowLeft = false; return; }
    if (e.key === 'ArrowRight' && rightDown) endRightHold(e, false);
  }, true);

  // 按住期间窗口失焦（切走标签页等）：还原临时 2x、清计时器，避免卡住
  window.addEventListener('blur', () => { if (rightDown) endRightHold(null, true); }, true);
})();
