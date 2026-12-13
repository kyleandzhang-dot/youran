import 'dart:math' as math;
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
