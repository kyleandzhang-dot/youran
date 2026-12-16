import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
  WebViewController? view;
  bool ready = false, failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  void fail() {
    if (mounted) setState(() => failed = true);
  }

  Future<void> start() async {
    try {
      final c = WebViewController();
      await c.setJavaScriptMode(JavaScriptMode.unrestricted);
      await c.addJavaScriptChannel(
        'NpcInspect',
        onMessageReceived: (msg) {
          if (mounted && ready) widget.onInspect(msg.message);
        },
      );
      await c.addJavaScriptChannel(
        'NpcRange',
        onMessageReceived: (msg) {
          if (mounted && ready) widget.onRange?.call(msg.message);
        },
      );
      await c.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => Uri.parse(r.url).scheme == 'file'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) async {
            try {
              if (!mounted || ready) return;
              await c.runJavaScript(
                await rootBundle.loadString('assets/tile/lab.js'),
              );
              ready = true;
              await send();
            } catch (_) {
              fail();
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => view = c);
      await c.loadFlutterAsset('assets/tile/index.html');
    } catch (_) {
      fail();
    }
  }

  Future<String?> capture(String id) async {
    if (!ready || view == null) return null;
    try {
      final result = await view!.runJavaScriptReturningResult(
        'window.npcVision(${jsonEncode(id)})',
      );
      final raw = result.toString();
      final value = raw.startsWith('"') ? jsonDecode(raw) : raw;
      return value is String && value.startsWith('data:image/jpeg;')
          ? value
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> send() async {
    if (!ready || !mounted) return;
    try {
      await view?.runJavaScript(
        '(()=>{const d=JSON.parse(${jsonEncode(widget.payload)});window.setNpcLab(d.people,d.focus,d.paused,d.revision,d.loot)})()',
      );
    } catch (_) {
      fail();
    }
  }

  @override
  void didUpdateWidget(NpcLabTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload != widget.payload) unawaited(send());
  }

  @override
  Widget build(BuildContext context) => failed
      ? const Center(child: Text('当前设备无法加载 3D 地形'))
      : view == null
      ? const Center(child: CircularProgressIndicator())
      : WebViewWidget(controller: view!);
}
