import 'dart:convert';
import 'dart:async';
import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class NpcLabTile extends StatefulWidget {
  const NpcLabTile(
    this.payload, {
    super.key,
    required this.onInspect,
    this.onRange,
  });
  final ValueChanged<String>? onRange;
  final ValueChanged<String> onInspect;
  final String payload;
  @override
  State<NpcLabTile> createState() => NpcLabTileState();
}

class NpcLabTileState extends State<NpcLabTile> {
  web.HTMLIFrameElement? frame;
  late final JSFunction listener = receive.toJS;
  Timer? timeout;
  bool ready = false, failed = false;
  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', listener);
    timeout = Timer(const Duration(seconds: 35), () {
      if (mounted && !ready) setState(() => failed = true);
    });
  }

  int serial = 0;
  final requests = <int, Completer<String?>>{};
  Future<String?> capture(String id) async {
    if (!ready) return null;
    final n = ++serial;
    final reply = Completer<String?>();
    requests[n] = reply;
    try {
      frame?.contentWindow?.postMessage(
        jsonEncode({'type': 'npc-view', 'id': id, 'serial': n}).toJS,
        web.window.location.origin.toJS,
      );
      return await reply.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
    } finally {
      requests.remove(n);
    }
  }

  void receive(web.MessageEvent e) {
    if (frame == null ||
        e.source != frame!.contentWindow ||
        e.origin != web.window.location.origin ||
        !e.data.isA<JSString>()) {
      return;
    }
    final message = (e.data as JSString).toDart;
    if (message.startsWith('npc-view:')) {
      final end = message.indexOf(':', 9);
      if (end > 9) {
        final value = message.substring(end + 1);
        requests
            .remove(int.tryParse(message.substring(9, end)))
            ?.complete(value.isEmpty ? null : value);
      }
      return;
    }
    if (message.startsWith('npc-range:') && ready) {
      widget.onRange?.call(message.substring('npc-range:'.length));
      return;
    }
    if (message.startsWith('npc-inspect:') && ready) {
      widget.onInspect(message.substring('npc-inspect:'.length));
      return;
    }
    if (message != 'npc-lab-ready') return;
    ready = true;
    timeout?.cancel();
    send();
  }

  void send() {
    if (ready) {
      frame?.contentWindow?.postMessage(
        widget.payload.toJS,
        web.window.location.origin.toJS,
      );
    }
  }

  @override
  void didUpdateWidget(NpcLabTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload != widget.payload) send();
  }

  @override
  void dispose() {
    timeout?.cancel();
    web.window.removeEventListener('message', listener);
    frame?.src = 'about:blank';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? const Center(child: Text('地形载入失败，请检查 WebGL'))
      : HtmlElementView.fromTagName(
          tagName: 'iframe',
          onElementCreated: (element) {
            frame = element as web.HTMLIFrameElement;
            frame!.style.border = '0';

            frame!.title = '雨中荷塘 · NPC 观察';
            frame!.src = Uri.parse(
              web.document.baseURI,
            ).resolve('assets/assets/tile/index.html#npc-lab').toString();
          },
        );
}
