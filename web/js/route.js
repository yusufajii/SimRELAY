// Orthogonal grid router for the communication layer of the SLD.
// Rules: symbols, busbars and text labels are obstacles; power conductors may only be crossed at a
// right angle (drawn with a hop), never followed; a link never runs on top of a link of another
// protocol (links of the same protocol may share a trunk); a link never turns on a crossing.

class Heap {
  constructor() { this.k = []; this.v = []; }
  get size() { return this.k.length; }
  push(key, val) {
    const k = this.k, v = this.v; let i = k.length; k.push(key); v.push(val);
    while (i > 0) { const p = (i - 1) >> 1; if (k[p] <= key) break; k[i] = k[p]; v[i] = v[p]; i = p; }
    k[i] = key; v[i] = val;
  }
  pop() {
    const k = this.k, v = this.v, top = v[0], lk = k.pop(), lv = v.pop(), n = k.length;
    if (n) {
      let i = 0;
      for (;;) {
        let c = 2 * i + 1; if (c >= n) break;
        if (c + 1 < n && k[c + 1] < k[c]) c++;
        if (k[c] >= lk) break;
        k[i] = k[c]; v[i] = v[c]; i = c;
      }
      k[i] = lk; v[i] = lv;
    }
    return top;
  }
}

const DX = [1, 0, -1, 0], DY = [0, 1, 0, -1];      // 0 right, 1 down, 2 left, 3 up

export class Grid {
  constructor(x0, y0, x1, y1, s = 6) {
    this.s = s;
    this.x0 = Math.floor(x0 / s) * s; this.y0 = Math.floor(y0 / s) * s;
    this.W = Math.ceil((x1 - this.x0) / s) + 1; this.H = Math.ceil((y1 - this.y0) / s) + 1;
    const n = this.W * this.H;
    this.block = new Uint8Array(n);      // hard obstacle
    this.soft = new Uint8Array(n);       // ring around an obstacle (kept clear when possible)
    this.pH = new Uint8Array(n); this.pV = new Uint8Array(n);       // power conductors
    this.cH = new Int16Array(n).fill(-1); this.cV = new Int16Array(n).fill(-1);   // links: protocol index
    this.power = [];                     // power segments for the hops
  }
  i(x) { return Math.round((x - this.x0) / this.s); }
  j(y) { return Math.round((y - this.y0) / this.s); }
  X(i) { return this.x0 + i * this.s; }
  Y(j) { return this.y0 + j * this.s; }
  ok(i, j) { return i >= 0 && j >= 0 && i < this.W && j < this.H; }
  id(i, j) { return j * this.W + i; }

  // Cells whose centre lies inside the rectangle (grown by pad) become obstacles.
  // kind 1: symbol (never crossed); kind 2: text (crossed only as a last resort, see route()).
  rect(x0, y0, x1, y1, pad = 3, kind = 1) {
    const i0 = Math.ceil((x0 - pad - this.x0) / this.s), i1 = Math.floor((x1 + pad - this.x0) / this.s);
    const j0 = Math.ceil((y0 - pad - this.y0) / this.s), j1 = Math.floor((y1 + pad - this.y0) / this.s);
    for (let j = j0 - 1; j <= j1 + 1; j++) for (let i = i0 - 1; i <= i1 + 1; i++) {
      if (!this.ok(i, j)) continue;
      const n = this.id(i, j);
      if (i >= i0 && i <= i1 && j >= j0 && j <= j1) { if (this.block[n] !== 1) this.block[n] = kind; } else this.soft[n] = 1;
    }
  }
  isFree(x0, y0, x1, y1, pad = 4) {
    const i0 = Math.ceil((x0 - pad - this.x0) / this.s), i1 = Math.floor((x1 + pad - this.x0) / this.s);
    const j0 = Math.ceil((y0 - pad - this.y0) / this.s), j1 = Math.floor((y1 + pad - this.y0) / this.s);
    for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
      if (!this.ok(i, j)) return false;
      const n = this.id(i, j);
      if (this.block[n] || this.pH[n] || this.pV[n] || this.cH[n] >= 0 || this.cV[n] >= 0) return false;
    }
    return true;
  }
  // Power conductor: an orthogonal segment is crossable at a right angle; anything else is an obstacle.
  seg(x0, y0, x1, y1) {
    if (Math.abs(y0 - y1) < 0.5) {
      const j = this.j(y0), a = this.i(Math.min(x0, x1)), b = this.i(Math.max(x0, x1));
      for (let i = a; i <= b; i++) if (this.ok(i, j)) this.pH[this.id(i, j)] = 1;
      this.power.push({ h: true, c: y0, a: Math.min(x0, x1), b: Math.max(x0, x1) });
    } else if (Math.abs(x0 - x1) < 0.5) {
      const i = this.i(x0), a = this.j(Math.min(y0, y1)), b = this.j(Math.max(y0, y1));
      for (let j = a; j <= b; j++) if (this.ok(i, j)) this.pV[this.id(i, j)] = 1;
      this.power.push({ h: false, c: x0, a: Math.min(y0, y1), b: Math.max(y0, y1) });
    } else this.rect(Math.min(x0, x1), Math.min(y0, y1), Math.max(x0, x1), Math.max(y0, y1), 2);
  }
  // Free cells on the ring just outside a rectangle: where a link may leave or reach a node.
  ring(x0, y0, x1, y1, gap = 1, relax = false) {
    const i0 = Math.floor((x0 - this.x0) / this.s) - gap, i1 = Math.ceil((x1 - this.x0) / this.s) + gap;
    const j0 = Math.floor((y0 - this.y0) / this.s) - gap, j1 = Math.ceil((y1 - this.y0) / this.s) + gap;
    // side cells only (no corners), and only where a straight stub meets the rectangle
    const out = [];
    for (let i = i0 + 1; i < i1; i++) if (this.X(i) >= x0 + 1 && this.X(i) <= x1 - 1) for (const j of [j0, j1]) out.push([i, j, j === j0 ? 3 : 1]);
    for (let j = j0 + 1; j < j1; j++) if (this.Y(j) >= y0 + 1 && this.Y(j) <= y1 - 1) for (const i of [i0, i1]) out.push([i, j, i === i0 ? 2 : 0]);
    return out.filter(([i, j]) => { if (!this.ok(i, j)) return false; const n = this.id(i, j); return (relax ? this.block[n] !== 1 : !this.block[n]) && !this.pH[n] && !this.pV[n]; })
      .map(([i, j, d]) => ({ n: this.id(i, j), d }));
  }
  // A* over (cell, direction). starts: [{n, d}] where d is the direction leaving the node.
  route(starts, goals, p, relax = false) {
    const W = this.W, N = W * this.H;
    if (!starts.length || !goals.length) return null;
    const goal = new Map(goals.map(g => [g.n, g.d]));
    let gi0 = Infinity, gi1 = -1, gj0 = Infinity, gj1 = -1;
    for (const g of goals) { const i = g.n % W, j = (g.n / W) | 0; gi0 = Math.min(gi0, i); gi1 = Math.max(gi1, i); gj0 = Math.min(gj0, j); gj1 = Math.max(gj1, j); }
    const h = n => { const i = n % W, j = (n / W) | 0; return Math.max(0, gi0 - i, i - gi1) + Math.max(0, gj0 - j, j - gj1); };
    const g = new Float32Array(N * 4).fill(Infinity), from = new Int32Array(N * 4).fill(-1);
    const heap = new Heap();
    for (const s of starts) { const st = s.n * 4 + s.d; g[st] = 0; heap.push(h(s.n), st); }
    const TURN = 4, CROSS = 7, LCROSS = 3, SOFT = 1.6, NEARP = 1.2, SHARE = 0.75, SIDE_SAME = 2.2, SIDE_OTHER = 1.8;
    // a crossing: a conductor or a link of another protocol (a link may turn onto its own trunk)
    const busy = n => this.pH[n] || this.pV[n] || (this.cH[n] >= 0 && this.cH[n] !== p) || (this.cV[n] >= 0 && this.cV[n] !== p);
    let end = -1, it = 0;
    while (heap.size && it++ < 400000) {
      const st = heap.pop(), n = st >> 2, d = st & 3, gc = g[st];
      if (goal.has(n) && goal.get(n) === (d + 2) % 4) { end = st; break; }
      const i = n % W, j = (n / W) | 0;
      const onCross = busy(n);
      for (let nd = 0; nd < 4; nd++) {
        if (nd === (d + 2) % 4) continue;
        if (nd !== d && onCross) continue;            // no turn on a crossing
        const ni = i + DX[nd], nj = j + DY[nd];
        if (!this.ok(ni, nj)) continue;
        const m = ni + nj * W;
        const hor = nd === 0 || nd === 2;
        let c = 1 + (nd !== d ? TURN : 0);
        if (this.block[m] && !goal.has(m)) {
          if (!(relax && this.block[m] === 2)) continue;
          c += 30;                                     // last resort: over a text label, never over a symbol
        }
        if (hor ? this.pH[m] : this.pV[m]) continue;             // never along a conductor
        if (hor ? this.pV[m] : this.pH[m]) {
          c += CROSS + (this.soft[m] ? 14 : 0);        // cross on a clear span, away from symbols, where possible
        }
        const same = hor ? this.cH[m] : this.cV[m], other = hor ? this.cV[m] : this.cH[m];
        if (same >= 0 && same !== p) continue;                   // never on top of another protocol
        if (same === p) c -= SHARE;                             // share a trunk with the same protocol
        else {
          // running beside another link: merge with the same protocol instead, keep apart from others
          const s1 = hor ? (nj > 0 ? this.cH[m - W] : -1) : (ni > 0 ? this.cV[m - 1] : -1);
          const s2 = hor ? (nj < this.H - 1 ? this.cH[m + W] : -1) : (ni < W - 1 ? this.cV[m + 1] : -1);
          if (s1 === p || s2 === p) c += SIDE_SAME;
          else if (s1 >= 0 || s2 >= 0) c += SIDE_OTHER;
        }
        if (other >= 0 && other !== p) c += LCROSS;
        if (this.soft[m]) c += SOFT;
        // keep one cell of clearance beside a parallel conductor
        if (hor ? (this.ok(ni, nj - 1) && this.pH[m - W]) || (this.ok(ni, nj + 1) && this.pH[m + W]) : (this.ok(ni - 1, nj) && this.pV[m - 1]) || (this.ok(ni + 1, nj) && this.pV[m + 1])) c += NEARP;
        const ns = m * 4 + nd, ng = gc + c;
        if (ng < g[ns]) { g[ns] = ng; from[ns] = st; heap.push(ng + h(m), ns); }
      }
    }
    if (end < 0) return null;
    const cells = [];
    for (let st = end; st >= 0; st = from[st]) cells.push(st >> 2);
    cells.reverse();
    return cells;
  }
  // Mark a routed path so later links keep off it.
  commit(cells, p) {
    for (let k = 0; k < cells.length; k++) {
      const n = cells[k], a = cells[k - 1], b = cells[k + 1];
      const hor = x => x !== undefined && Math.abs(x - n) === 1, ver = x => x !== undefined && Math.abs(x - n) === this.W;
      if (hor(a) || hor(b)) this.cH[n] = p;
      if (ver(a) || ver(b)) this.cV[n] = p;
    }
  }
  // Cell path to corner points (user coordinates).
  points(cells) {
    const pts = cells.map(n => [this.X(n % this.W), this.Y((n / this.W) | 0)]);
    const out = [pts[0]];
    for (let k = 1; k < pts.length - 1; k++) {
      const [a, b, c] = [out[out.length - 1], pts[k], pts[k + 1]];
      if ((a[0] === b[0] && b[0] === c[0]) || (a[1] === b[1] && b[1] === c[1])) continue;
      out.push(b);
    }
    if (pts.length > 1) out.push(pts[pts.length - 1]);
    return out;
  }
}

// SVG path through orthogonal points with a hop (half circle) where it crosses one of `cross`
// (segments { h, c, a, b }) at a right angle. Horizontal hops bulge up, vertical hops bulge right.
export function hopPath(pts, cross, r = 4) {
  let d = `M${pts[0][0]},${pts[0][1]}`;
  for (let k = 1; k < pts.length; k++) {
    const [x0, y0] = pts[k - 1], [x1, y1] = pts[k];
    const hor = y0 === y1, sgn = hor ? Math.sign(x1 - x0) : Math.sign(y1 - y0);
    const lo = hor ? Math.min(x0, x1) : Math.min(y0, y1), hi = hor ? Math.max(x0, x1) : Math.max(y0, y1), c = hor ? y0 : x0;
    const hits = cross.filter(s => s.h !== hor && s.c > lo + r + 1 && s.c < hi - r - 1 && c > s.a - 0.5 && c < s.b + 0.5).map(s => s.c);
    const at = [...new Set(hits)].sort((a, b) => sgn * (a - b));
    for (const v of at) {
      if (hor) d += ` L${v - sgn * r},${y0} A${r},${r} 0 0 ${sgn > 0 ? 1 : 0} ${v + sgn * r},${y0}`;
      else d += ` L${x0},${v - sgn * r} A${r},${r} 0 0 ${sgn > 0 ? 1 : 0} ${x0},${v + sgn * r}`;
    }
    d += ` L${x1},${y1}`;
  }
  return d;
}

export function segments(pts) {
  const out = [];
  for (let k = 1; k < pts.length; k++) {
    const [x0, y0] = pts[k - 1], [x1, y1] = pts[k];
    if (y0 === y1) out.push({ h: true, c: y0, a: Math.min(x0, x1), b: Math.max(x0, x1) });
    else out.push({ h: false, c: x0, a: Math.min(y0, y1), b: Math.max(y0, y1) });
  }
  return out;
}
