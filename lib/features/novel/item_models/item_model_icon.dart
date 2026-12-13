import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'item_model_raster.dart';

/// Bag, drag and native preview reuse one locally rendered/cached thumbnail.
class ItemModelIcon extends StatelessWidget {
  const ItemModelIcon({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.fallback = const SizedBox.shrink(),
  });
  final String source;
  final double? width, height;
  final Widget fallback;
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: ItemModelRaster.png(source),
    builder: (context, snapshot) => snapshot.hasData
        ? Image.memory(
            snapshot.data!,
            width: width,
            height: height,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          )
        : SizedBox(width: width, height: height, child: fallback),
  );
}
