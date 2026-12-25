import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'novel_landscape_depth.dart';
import 'novel_three_scene.dart';

State<ThreeScene> webSceneState() => _BrowserScene();

class _BrowserScene extends State<ThreeScene> {
  web.HTMLIFrameElement? frame;
  late final JSFunction listener = receive.toJS;
  late final Timer timeout;
  bool ready = false, started = false, failed = false;
  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', listener);
    timeout = Timer(const Duration(seconds: 45), () => fail('WebGL timeout'));
  }

  void fail(Object error) {
    if (!mounted || failed) return;
    failed = true;
    timeout.cancel();
    widget.onError(error);
  }

  void receive(web.MessageEvent event) {
    if (!mounted ||
        failed ||
        frame == null ||
        event.source != frame!.contentWindow ||
        event.origin != web.window.location.origin ||
        !event.data.isA<JSString>())
      return;
    try {
      final value = (event.data as JSString).toDart;
      if (value == 'ready') {
        if (!started) {
          started = true;
          unawaited(upload());
        }
        return;
      }
      final data = jsonDecode(value) as Map;
      if (data['error'] != null) return fail(data['error']);
      if (data['layout'] is Map) {
        widget.onLayout?.call(Map<String, dynamic>.from(data['layout'] as Map));
        return;
      }
      if (data['npcReady'] is List) {
        widget.onNpcReady?.call(
          (data['npcReady'] as List).cast<String>().toSet(),
        );
        return;
      }
      if (data['walk'] is List) {
        widget.receiveWalk(data['walk'] as List);
        return;
      }
      if (data['editorExit'] == true) {
        widget.onEditorExit?.call();
        return;
      }
      if (data['source'] is String) {
        widget.onSource?.call(data['source'] as String);
        return;
      }
      final ground = ThreeGround(data);
      timeout.cancel();
      widget.onGround(ground);
      if (!ready) {
        ready = true;
        send();
      }
    } catch (e) {
      fail(e);
    }
  }

  Future<void> upload() async {
    try {
      if (widget.sourceOverride != null) {
        final src = widget.sourceOverride!;
        send(src.substring(src.indexOf(',') + 1));
        return;
      }
      final bytes = await widget.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (!mounted || failed) return;
      if (bytes == null) throw StateError('Missing scene pixels');
      final png = bytes.buffer.asUint8List(
        bytes.offsetInBytes, bytes.lengthInBytes,
      );
      final street = await landscapeStreet(widget.street, widget.image, png);
      if (!mounted || failed) return;
      send(base64Encode(png), street);
    } catch (e) {
      fail(e);
    }
  }

  void send([String? image, Map<String, dynamic>? street]) {
    final message = jsonEncode({
      'params': jsonDecode(widget.params),
      'paused': widget.paused,
      'editing': widget.editing,
      if (image != null) 'image': image,
      if (image != null) 'buildings': widget.buildings,
      if (image != null) 'street': street ?? widget.street,
    });
    frame?.contentWindow?.postMessage(
      message.toJS,
      web.window.location.origin.toJS,
    );
  }

  void configure() {
    frame?.style.pointerEvents = widget.editing ? 'auto' : 'none';
    frame?.style.visibility = ready && !widget.paused ? 'visible' : 'hidden';
  }

  @override
  void didUpdateWidget(ThreeScene old) {
    super.didUpdateWidget(old);
    configure();
    if (ready &&
        (widget.params != old.params ||
            widget.paused != old.paused ||
            widget.editing != old.editing))
      send();
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', listener);
    timeout.cancel();
    frame?.src = 'about:blank';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      frame = element as web.HTMLIFrameElement;
      frame!.style.border = '0';
      frame!.title = 'Three.js 场景';
      configure();
      frame!.src = Uri.parse(
        web.document.baseURI,
      ).resolve('assets/assets/tile/index.html?plate=outdoor3#yoran').toString();
    },
  );
}

Widget rehearsalView() => HtmlElementView.fromTagName(
  tagName: 'iframe',
  onElementCreated: (element) {
    final iframe = element as web.HTMLIFrameElement;
    iframe.style.border = '0';
    iframe.title = '议事堂 · 舞台排演';
    iframe.src = Uri.parse(web.document.baseURI)
        .resolve('assets/assets/tile/rehearsal.html').toString();
  },
);
