import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';

void main() {
  testWidgets('Pocket grid scrolls vertically and drags sideways to the scene', (tester) async {
    final items = List.generate(14, (i) => NovelInventoryItem(
        id: 'i$i', name: '物品$i', itemType: 'quest', quantity: 1));
    String? picked, dropped;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Row(children: [
      Expanded(child: DragTarget<NovelInventoryItem>(
        onAcceptWithDetails: (d) => dropped = d.data.id,
        builder: (_, __, ___) => const ColoredBox(color: Colors.white, child: SizedBox.expand()),
      )),
      SizedBox(width: 180, child: NovelQuickItemBar(axis:Axis.vertical, pocket:true,
        items: items, selectedId: '', onSelected: (item) => picked = item.id,
        onDragging: (_) {})),
    ]))));
    Finder slot(int n) => find.byKey(ValueKey('pocket-item-i$n'));
    expect(tester.getCenter(slot(0)).dy, tester.getCenter(slot(2)).dy);
    expect(slot(8).hitTestable(), findsOneWidget);
    expect(slot(9).hitTestable(), findsNothing);
    final tile = tester.widget<AnimatedContainer>(slot(0));
    expect((tile.decoration as BoxDecoration).shape, BoxShape.rectangle);
    expect(tester.getRect(slot(0)).contains(tester.getCenter(find.text('物品0'))), isTrue);
    await tester.tap(slot(1));
    expect(picked, 'i1');
    await tester.drag(slot(0), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(dropped, 'i0');
    await tester.drag(slot(7), const Offset(0, -130));
    await tester.pumpAndSettle();
    expect(slot(11).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Drag guide paints and clears without intercepting the scene', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Stack(children:[
      Positioned.fill(child:NovelItemDragGuide()),
    ]))));
    novelItemDragPath.value=const NovelItemDragPath(Offset(20,20),Offset(120,120));
    await tester.pump();
    expect(tester.takeException(),isNull);
    novelItemDragPath.value=null;
    await tester.pump();
    expect(tester.takeException(),isNull);
  });
  test('Legacy world materials are quest items; potions and equipment stay separate', () {
    final wood=NovelInventoryItem.fromJson({'id':'wood','name':'木柴','type':'misc','quantity':2});
    expect(wood.isQuestItem,true);
    expect(wood.canReference,true);
    expect(wood.id,'wood');
    expect(wood.quantity,2);
    for (final kind in ['weapon','armor','accessory','consumable','health_potion','energy_potion','gift']) {
      expect(NovelInventoryItem.fromJson({'id':'i','name':'物品','type':kind}).isQuestItem,false);
    }
  });
  const water=NovelInventoryItem(id:'real-water-id',name:'清水',itemType:'quest',quantity:2);
  testWidgets('Drop circle changes red and green; releasing on red silently cancels', (tester) async {
    var placements=0;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Row(children:[
      SizedBox(width:220,height:160,child:NovelItemPlacementTarget(
        canPlace:(offset)=>offset.dx>120,onPlaced:(_,__)=>placements++,
        child:const ColoredBox(color:Colors.white))),
      SizedBox(width:52,height:362,child:NovelQuickItemBar(axis:Axis.vertical,items:const [water],
        selectedId:'',onSelected:(_) {},onDragging:(_) {})),
    ]))));
    final targetY=tester.getCenter(find.byType(NovelItemPlacementTarget)).dy;
    var gesture=await tester.startGesture(tester.getCenter(find.text('清水')));
    await gesture.moveBy(const Offset(-24,0));await tester.pump();
    await gesture.moveTo(Offset(170,targetY));await tester.pump();
    expect(novelItemDragPath.value?.canDrop,true);
    await gesture.moveTo(Offset(50,targetY));await tester.pump();
    expect(novelItemDragPath.value?.canDrop,false);
    await gesture.up();await tester.pumpAndSettle();
    expect(placements,0);
    expect(find.text('2'),findsOneWidget);
    expect(find.byType(SnackBar),findsNothing);
    expect(novelItemDragPath.value,isNull);
    gesture=await tester.startGesture(tester.getCenter(find.text('清水')));
    await gesture.moveBy(const Offset(-24,0));await tester.pump();
    await gesture.moveTo(Offset(170,targetY));await tester.pump();
    expect(novelItemDragPath.value?.canDrop,true);
    await gesture.up();await tester.pumpAndSettle();
    expect(placements,1);
  });
  testWidgets('Side rail drags immediately into input reference without a hold', (tester) async {
    NovelInventoryItem? reference;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Row(children:[
      SizedBox(width:220,height:100,child:NovelItemReferenceTarget(onReferenced:(i)=>reference=i,
        child:const Center(child:Text('输入框')))),
      SizedBox(width:52,height:362,child:NovelQuickItemBar(axis:Axis.vertical,items:const [water],selectedId:'',onSelected:(_) {},onDragging:(_) {})),
    ]))));
    final gesture=await tester.startGesture(tester.getCenter(find.text('清水')));
    await gesture.moveBy(const Offset(-24,0));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('输入框')));
    await tester.pump();await gesture.up();await tester.pumpAndSettle();
    expect(reference?.id,'real-water-id');
    expect(find.text('2'),findsOneWidget);
  });
  testWidgets('Vertical rail only creates occupied slots and keeps labels inside', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:52,height:362,
      child:NovelQuickItemBar(axis:Axis.vertical,items:const [water],selectedId:'',onSelected:(_) {},onDragging:(_) {})))));
    final first=tester.getRect(find.byKey(const ValueKey('novel-quick-slot-0')));
    expect(find.byKey(const ValueKey('novel-quick-slot-1')),findsNothing);
    final name=tester.getRect(find.text('清水'));
    expect(name.bottom,lessThan(first.bottom));
    expect(name.top,greaterThan(first.center.dy));
    expect(tester.takeException(),isNull);
  });
  testWidgets('Empty inventory hides the entire quick bar', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:408,
      child:NovelQuickItemBar(items:const [],selectedId:'',onSelected:(_) {},onDragging:(_) {})))));
    expect(find.byType(ListView), findsNothing);
    expect(find.text('?'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Quantity is a small number in the slot top right', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:408,
      child:NovelQuickItemBar(items:const [water],selectedId:'',onSelected:(_) {},onDragging:(_) {})))));
    final slot=tester.getRect(find.byKey(const ValueKey('novel-quick-slot-0')));
    final count=tester.getRect(find.byKey(const ValueKey('quick-item-count-real-water-id')));
    expect(count.center.dx,greaterThan(slot.center.dx));
    expect(count.center.dy,lessThan(slot.center.dy));
    expect(find.text('×2'),findsNothing);
    // The fallback question mark has a white outline and a green fill.
    expect(find.text('?'), findsNWidgets(2));
    final box = tester.widget<AnimatedContainer>(find.byKey(const ValueKey('novel-quick-slot-0')));
    expect((box.decoration as BoxDecoration).color, const Color(0x09F4F7EF));
    expect(tester.takeException(),isNull);
  });
  testWidgets('Quick bar shows quest items and excludes equipment and potions', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:300,
      child:NovelQuickItemBar(items:const [water,
        NovelInventoryItem(id:'sword',name:'短剑',itemType:'weapon',quantity:1),
        NovelInventoryItem(id:'potion',name:'恢复药水',itemType:'consumable',quantity:2),
      ],selectedId:'',onSelected:(_) {},onDragging:(_) {})))));
    expect(find.text('清水'),findsOneWidget);
    expect(find.text('短剑'),findsNothing);
    expect(find.text('恢复药水'),findsNothing);
  });
  testWidgets('Click references the actual inventory ID', (tester) async {
    NovelInventoryItem? selected;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:300,
      child:NovelQuickItemBar(items:const [water],selectedId:'',onSelected:(i)=>selected=i,onDragging:(_) {})))));
    await tester.tap(find.text('清水'));
    expect(selected?.id,'real-water-id');
    expect(find.text('2'),findsOneWidget);
  });
  testWidgets('Directional drag sends a real item onto a target', (tester) async {
    NovelInventoryItem? received;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Column(children:[
      SizedBox(width:300,child:NovelQuickItemBar(items:const [water],selectedId:'',onSelected:(_) {},onDragging:(_) {})),
      SizedBox(height:120,child:DragTarget<NovelInventoryItem>(onAcceptWithDetails:(d)=>received=d.data,
        builder:(_,__,___)=>const Center(child:Text('NPC')))),
    ]))));
    final gesture=await tester.startGesture(tester.getCenter(find.text('清水')));
    await gesture.moveBy(const Offset(0,24));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('NPC')));
    await tester.pump();await gesture.up();await tester.pumpAndSettle();
    expect(received?.id,'real-water-id');
  });
  testWidgets('Cancel target accepts a drag without referencing an item', (tester) async {
    var selected=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Column(children:[
      SizedBox(width:300,child:NovelQuickItemBar(items:const [water],selectedId:'',onSelected:(_)=>selected=true,onDragging:(_) {})),
      const NovelItemCancelTarget(),
    ]))));
    final gesture=await tester.startGesture(tester.getCenter(find.text('清水')));
    await gesture.moveBy(const Offset(0,24));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byType(NovelItemCancelTarget)));
    await tester.pump();await gesture.up();await tester.pumpAndSettle();
    expect(selected,false);
    expect(find.text('2'),findsOneWidget);
  });
}
