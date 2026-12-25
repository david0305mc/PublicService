// Keep real, non-overlapping time ranges. Two timers covering the same minute
// (including offline devices) must only contribute one minute to the total.
export function unionRanges(...lists) {
  const ranges = lists.flat().filter(r => Array.isArray(r) && r.length === 2 &&
    r.every(t => Number.isSafeInteger(t) && t >= 0 && t <= 8640000000000000) && r[1] > r[0]);
  const merged = [];
  for (const [start,end] of ranges.sort((a,b)=>a[0]-b[0])) {
    const last = merged.at(-1);
    if (last && start <= last[1]) last[1] = Math.max(last[1],end);
    else merged.push([start,end]);
  }
  return merged;
}

export function timeOnDay(ranges, key) {
  const day = new Date(key + 'T00:00:00');
  const start = day.getTime();
  const end = day.setDate(day.getDate()+1);
  return ranges.reduce((ms,[a,b])=>ms+Math.max(0,Math.min(b,end)-Math.max(a,start)),0);
}

export function duration(ms) {
  const s = Math.floor(ms/1000);
  return [Math.floor(s/3600),Math.floor(s/60)%60,s%60].map(n=>String(n).padStart(2,'0')).join(':');
}
