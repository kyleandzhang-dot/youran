import 'dart:typed_data';
import 'package:flutter/material.dart';

class StreetDestination {
  const StreetDestination({
    required this.name,
    required this.image,
    this.nightImage,
    required this.open,
    this.onTap,
  });
  final String name;
  final Uint8List image;
  final Uint8List? nightImage;
  final bool open;
  final VoidCallback? onTap;
}

/// The shop cutouts are already keyed by the renderer. No second network load.
class StreetBoardDock extends StatelessWidget {
  const StreetBoardDock({
    super.key,
    required this.destinations,
    this.night = 0,
  });
  final double night;
  final List<StreetDestination> destinations;

  Widget _tile(StreetDestination shop) {
    final dark = night >= .5;
    final lit = dark && shop.open && shop.nightImage != null;
    return Image.memory(
      lit ? shop.nightImage! : shop.image,
      key: ValueKey((shop.image, dark, shop.open)),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      color: shop.open
          ? null
          : (dark ? const Color(0xbb586888) : const Color(0xaaacb3b9)),
      colorBlendMode: BlendMode.modulate,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = (box.maxHeight * 1.06).clamp(80.0, 162.0);
      return Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final shop in destinations)
                Semantics(
                  button: true,
                  enabled: shop.onTap != null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: shop.onTap,
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 3,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xfffefefc),
                        borderRadius: BorderRadius.circular(
                          box.maxHeight * .18,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x18364b61),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      width: width,
                      height: box.maxHeight - 6,
                      child: Column(
                        children: [
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 500),
                              child: _tile(shop),
                            ),
                          ),
                          SizedBox(
                            height: (box.maxHeight * .24).clamp(15.0, 22.0),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                shop.open ? shop.name : '${shop.name} · 休息中',
                                style: TextStyle(
                                  color: shop.open
                                      ? const Color(0xff35475b)
                                      : const Color(0xff49586b),
                                  fontWeight: FontWeight.w700,
                                  shadows: const [
                                    Shadow(color: Colors.white, blurRadius: 4),
                                  ],
                                  fontSize: (box.maxHeight * .18).clamp(
                                    11.0,
                                    16.0,
                                  ),
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
