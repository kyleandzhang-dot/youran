import 'package:web/web.dart' as web;

void setPreviewOrientation(bool landscape) {
  web.window.dispatchEvent(
    web.Event(landscape ? 'yoran-landscape' : 'yoran-portrait'),
  );
}
