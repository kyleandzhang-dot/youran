import 'dart:ui' show Offset, Rect;
import 'dart:math' as math;
const novelNearbyVoiceRadius = 8.232;
const novelPrivateTalkRadius = .18;

bool novelCanPrivateTalk(Map<String,dynamic>? snapshot, String targetId) {
  if (snapshot == null || targetId.isEmpty) return false;
  final player = snapshot['player'];
  if (player is! Map) return false;
  final matches = (snapshot['actors'] as List? ?? const []).where((a) => '${a['id']}' == targetId);
  if (matches.isEmpty) return false;
  final actor = matches.first;
  if (actor['room_id'] != player['room_id']) return false;
  final x = (player['x'] as num?)?.toDouble(), y = (player['y'] as num?)?.toDouble();
  final tx = (actor['x'] as num?)?.toDouble(), ty = (actor['y'] as num?)?.toDouble();
  if (x == null || y == null || tx == null || ty == null ||
      ![x,y,tx,ty].every((n) => n.isFinite) || math.sqrt(math.pow(tx-x,2)+math.pow(ty-y,2)) > novelPrivateTalkRadius) return false;
  // Keep the legacy map limit and cap large maps at conversational distance.
  final voice=player['voice'];
  if (voice != null) {
    if (voice is! List || voice.length != 4 || voice[0] is! num || voice[1] is! num) return false;
    final sx=(voice[0] as num).toDouble(), sy=(voice[1] as num).toDouble();
    if (!sx.isFinite || !sy.isFinite || sx<1 || sx>256 || sy<.1 || sy>256 ||
        Offset((tx-x)*sx,(ty-y)*sy).distance>1.35+1e-9) return false;
  }
  for (final box in snapshot['sound_blockers'] as List? ?? const []) {
    var lo=0.0, hi=1.0;
    var hit=true;
    for (final axis in ['x','y']) {
      final start=axis=='x'?x:y, end=axis=='x'?tx:ty;
      final min=(box[axis] as num).toDouble(), max=min+(box[axis=='x'?'w':'h'] as num).toDouble();
      final delta=end-start;
      if (delta.abs()<1e-8) { if(start<min || start>max) {hit=false;break;} }
      else {
        final a=(min-start)/delta,b=(max-start)/delta;
        lo=math.max(lo,math.min(a,b));hi=math.min(hi,math.max(a,b));
        if(lo>hi) {hit=false;break;}
      }
    }
    if(hit && hi>0 && lo<1) return false;
  }
  return true;
}


bool novelSceneShowActorActions(Map<String,dynamic> approach) =>
    approach['status'] == 'arrived' && approach['item_mode'] != true;

// Ground dimensions in standing heights, independent of camera zoom and pitch.
Offset novelHearingScale(double width, double depth, double height) => Offset(
  (width / height).clamp(1.0, 256.0).toDouble(),
  (depth / height).clamp(.1, 256.0).toDouble(),
);

Offset novelFacingVector(String facing) => switch(facing) {
  'E'=>const Offset(1,0), 'W'=>const Offset(-1,0),
  'N'=>const Offset(0,-1), _=>const Offset(0,1)
};

List<Offset> novelHearingOutline(Offset origin,Offset forward,Offset scale,List<Rect> blockers) {
  return List.generate(128,(index) {
    final angle=2*math.pi*index/128;
    final x=math.cos(angle),y=math.sin(angle);
    final cosine=forward.dx*x+forward.dy*y;
    final radius = novelNearbyVoiceRadius * (.85 + .5*cosine + .1*cosine*cosine);
    final delta=Offset(radius*x/scale.dx,radius*y/scale.dy);
    var end=1.0;
    for(final box in blockers) {
      var lo=0.0,hi=end;
      for(var axis=0;axis<2;axis++) {
        final a=axis==0?origin.dx:origin.dy, d=axis==0?delta.dx:delta.dy;
        final min=axis==0?box.left:box.top,max=axis==0?box.right:box.bottom;
        if(d.abs()<1e-8) {
          if(a<min || a>max) {hi=-1;break;}
        } else {
          final p=(min-a)/d,q=(max-a)/d;
          lo=math.max(lo,math.min(p,q));hi=math.min(hi,math.max(p,q));
        }
      }
      if(hi>=lo && hi>0) end=lo;
    }
    if(delta.dx.abs()>1e-8) end=math.min(end,((delta.dx>0?1:0)-origin.dx)/delta.dx);
    if(delta.dy.abs()>1e-8) end=math.min(end,((delta.dy>0?1:0)-origin.dy)/delta.dy);
    return origin+delta*end;
  });
}
