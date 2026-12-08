param(
    [string]$Gateway = 'http://127.0.0.1:49620',
    [double]$Tolerance = 0.75
)

$ErrorActionPreference = 'Stop'

$js = @"
const EPS = $Tolerance;
const comps = await eda.sch_PrimitiveComponent.getAll(undefined, false);
const wires = await eda.sch_PrimitiveWire.getAll();
const allPins = [];
for (const c of comps) {
  try {
    const pins = await eda.sch_PrimitiveComponent.getAllPinsByPrimitiveId(c.primitiveId);
    for (const p of pins || []) {
      allPins.push({
        componentId: c.primitiveId,
        designator: c.designator,
        componentType: c.componentType,
        net: c.net,
        pinNumber: p.pinNumber,
        x: Number(p.x),
        y: Number(p.y)
      });
    }
  } catch(e) {}
}
function close(a,b){ return Math.abs(Number(a)-Number(b)) <= EPS; }
function wirePoints(line){
  const pts = [];
  for(let i=0; i<(line || []).length; i+=2) pts.push([Number(line[i]), Number(line[i+1])]);
  return pts;
}
function touchWire(x,y){
  const hits = [];
  for(const w of wires){
    const pts = wirePoints(w.line);
    for(let i=0; i<pts.length-1; i++){
      const [x1,y1] = pts[i], [x2,y2] = pts[i+1];
      const zero = close(x1,x2) && close(y1,y2);
      if(close(y1,y2) && close(y,y1) && x >= Math.min(x1,x2)-EPS && x <= Math.max(x1,x2)+EPS) {
        hits.push({wireId:w.primitiveId, net:w.net, zero, segment:[x1,y1,x2,y2]});
      }
      if(!close(y1,y2) && close(x1,x2) && close(x,x1) && y >= Math.min(y1,y2)-EPS && y <= Math.max(y1,y2)+EPS) {
        hits.push({wireId:w.primitiveId, net:w.net, zero, segment:[x1,y1,x2,y2]});
      }
    }
  }
  return hits;
}
function touchForeignPin(markerId,x,y){
  return allPins
    .filter(p => p.componentId !== markerId && close(p.x,x) && close(p.y,y))
    .map(p => ({componentId:p.componentId, designator:p.designator, pin:p.pinNumber, componentType:p.componentType, net:p.net, x:p.x, y:p.y}));
}
const markers = comps
  .filter(c => c.componentType === 'netflag' || c.componentType === 'netport' ||
    String(c.net || '').startsWith('+') || ['GND','GNDA','AGND'].includes(String(c.net || '')))
  .map(f => {
    const x = Number(f.x), y = Number(f.y);
    const wireHits = touchWire(x,y);
    const realWireHits = wireHits.filter(h => !h.zero);
    const zeroWireHits = wireHits.filter(h => h.zero);
    const foreignPinHits = touchForeignPin(f.primitiveId,x,y);
    return {
      id: f.primitiveId,
      type: f.componentType,
      net: f.net,
      x, y,
      rotation: f.rotation,
      realWireHits,
      zeroWireHits,
      foreignPinHits,
      dangling: realWireHits.length === 0 && foreignPinHits.length === 0
    };
  });
return {
  ok: markers.every(m => !m.dangling),
  counts: {
    components: comps.length,
    wires: wires.length,
    pins: allPins.length,
    netMarkers: markers.length,
    dangling: markers.filter(m => m.dangling).length
  },
  dangling: markers.filter(m => m.dangling),
  suspicious: markers
    .filter(m => m.zeroWireHits.length > 0 || m.dangling)
    .map(m => ({
      id: m.id,
      net: m.net,
      x: m.x,
      y: m.y,
      dangling: m.dangling,
      realWireHits: m.realWireHits.length,
      zeroWireHits: m.zeroWireHits.length,
      foreignPinHits: m.foreignPinHits
    }))
};
"@

$body = @{ code = $js } | ConvertTo-Json -Compress
$response = Invoke-RestMethod -Uri "$Gateway/execute" -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 300
$response.result | ConvertTo-Json -Depth 20
